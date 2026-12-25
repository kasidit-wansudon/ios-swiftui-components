import Combine
import SwiftUI
import Testing
@testable import SwiftUIComponents

@MainActor @Suite struct ButtonWorkTests {
    let clock = ManualClock()

    @Test func aSecondTapDoesNothingWhileTheWorkRuns() async {
        let work = ButtonWork(clock: clock), order = Reply<Void>()
        for _ in 0..<5 { work.start { await order.get() } }
        await settle()
        #expect(order.asked == 1 && work.isRunning)
        await order.answer(())
        #expect(!work.isRunning)
        work.start { await order.get() }
        await settle()
        #expect(order.asked == 2)
        await order.answer(())
    }

    @Test func fastWorkShowsNoSpinner() async {
        let work = ButtonWork(clock: clock), reply = Reply<Void>()
        var shown: [Bool] = []
        let watcher = work.$showsSpinner.sink { shown.append($0) }
        defer { watcher.cancel() }
        work.start { await reply.get() }
        await clock.advance(0.19)
        await reply.answer(())
        #expect(!work.isRunning && !work.showsSpinner)
        await clock.advance(1)
        #expect(!shown.contains(true))           // not even for an instant
    }

    @Test func aSpinnerThatAppearedStaysAMoment() async {
        let work = ButtonWork(clock: clock), reply = Reply<Void>()
        work.start { await reply.get() }
        await clock.advance(0.2)
        #expect(work.showsSpinner)
        await reply.answer(())
        #expect(work.showsSpinner && work.isRunning)
        await clock.advance(0.4)
        #expect(!work.showsSpinner && !work.isRunning)
    }
}

@MainActor @Suite struct FieldTests {
    let clock = ManualClock()

    @Test func speaksUpWhenTheFieldIsLeftAndFollowsFromThenOn() {
        let field = FieldModel(rules: [.required("empty"), .email("no address")])
        field.leave()
        #expect(field.problem == nil)            // only passed through
        field.text = "ma"
        #expect(field.problem == nil)            // still typing
        field.leave()
        #expect(field.problem == "no address")
        field.text = "ma@example.com"
        #expect(field.problem == nil)            // repaired, without leaving again
        field.text = ""
        #expect(field.problem == "empty")
    }

    @Test func submittingShowsEveryMistake() async {
        let name = FieldModel(rules: [.required("name")]), mail = FieldModel("x", rules: [.email("mail")]), fine = FieldModel("ok")
        #expect(await !FieldModel.validate([name, mail, fine]))
        #expect(name.problem == "name" && mail.problem == "mail" && fine.problem == nil)
        (name.text, mail.text) = ("Mali", "mali@example.com")
        #expect(await FieldModel.validate([name, mail, fine]))
    }

    @Test func anOldAnswerDoesNotReplaceANewerOne() async {
        let first = Reply<String?>(), second = Reply<String?>()
        let field = FieldModel("admin", clock: clock) { $0 == "admin" ? await first.get() : await second.get() }
        field.leave()
        await settle()
        #expect(field.isChecking && first.asked == 1)
        field.text = "mali"
        await clock.advance(0.4)
        #expect(second.asked == 1)
        await second.answer(nil)
        await first.answer("taken")              // the slow server answers about "admin"
        #expect(field.problem == nil && !field.isChecking)
        #expect(await Outcome.of { await field.validate() } == true)
    }

    @Test func asksOnceAPauseAndNotForEveryKey() async {
        let reply = Reply<String?>()
        let field = FieldModel("m", rules: [.minimum(3, "short")], clock: clock) { _ in await reply.get() }
        field.leave()
        #expect(field.problem == "short")
        for text in ["mal", "mali", "malis"] {
            field.text = text
            await clock.advance(0.3)
        }
        #expect(reply.asked == 0 && field.isChecking)
        field.text = "ma"                        // breaks a rule: no question at all
        await clock.advance(1)
        #expect(reply.asked == 0 && !field.isChecking && field.problem == "short")
        field.text = "malis"
        await clock.advance(0.4)
        #expect(reply.asked == 1)
        await reply.answer("taken")
        #expect(field.problem == "taken")
    }

    @Test func leavingAndSubmittingTogetherAskOnce() async {
        let reply = Reply<String?>()
        let field = FieldModel("mali", clock: clock) { _ in await reply.get() }
        field.leave()
        let submit = Outcome { await field.validate() }
        await settle()
        #expect(reply.asked == 1)
        await reply.answer(nil)
        #expect(submit.value == true)
        #expect(await Outcome.of { await field.validate() } == true)   // the answer is known
        #expect(reply.asked == 1)
    }

    @Test func submittingJoinsACheckThatHasBegunAfterThePause() async {
        let reply = Reply<String?>()
        let field = FieldModel("m", rules: [.minimum(2, "short")], clock: clock) { _ in await reply.get() }
        field.leave()
        field.text = "mali"
        await clock.advance(0.4)
        #expect(reply.asked == 1)
        let submit = Outcome { await field.validate() }
        await settle()
        #expect(reply.asked == 1)
        await reply.answer(nil)
        #expect(submit.value == true)
    }

    @Test func submittingDoesNotWaitForThePause() async {
        let reply = Reply<String?>()
        let field = FieldModel("m", clock: clock) { _ in await reply.get() }
        field.leave()
        await settle()
        await reply.answer(nil)
        field.text = "mali"
        let submit = Outcome { await field.validate() }
        await settle()
        #expect(reply.asked == 2)
        await reply.answer("taken")
        #expect(submit.value == false)
        await clock.advance(1)
        #expect(reply.asked == 2 && field.problem == "taken")
        #expect(await Outcome.of { await field.validate() } == false)   // still taken, still known
    }

    @Test func aTextChangedDuringTheCheckIsNotValidated() async {
        let reply = Reply<String?>()
        let field = FieldModel("mali", clock: clock) { _ in await reply.get() }
        let submit = Outcome { await field.validate() }
        await settle()
        field.text = "admin"
        await reply.answer(nil)
        #expect(submit.value == false)
    }

    /// The name is checked by a server; the address, long found to be fine, is spoiled meanwhile.
    @Test func aFormIsNotValidWhenAnotherFieldWasChangedDuringTheCheck() async {
        let reply = Reply<String?>()
        let mail = FieldModel("mali@example.com", rules: [.email("mail")]), name = FieldModel("mali", clock: clock) { _ in await reply.get() }
        let submit = Outcome { await FieldModel.validate([mail, name]) }
        await settle()
        mail.text = "mali"
        await reply.answer(nil)
        #expect(submit.value == false)
        #expect(mail.problem == "mail")
    }

    @Test func rules() {
        let email = FieldModel.Rule.email("no").problem
        for good in ["", "a@b.co", "mali.s+news@mail.example.com", "มะลิ@ตัวอย่าง.ไทย"] { #expect(email(good) == nil, "\(good)") }
        for bad in ["a", "a@b", "a@b.", "@b.co", "a b@c.co", "a@b..co", "a@b@c.co", "a@b.co "] { #expect(email(bad) == "no", "\(bad)") }
        #expect(FieldModel.Rule.required("no").problem(" \n") == "no")
        #expect(FieldModel.Rule.minimum(3, "no").problem("") == nil)      // that is for `required` to say
        #expect(FieldModel.Rule.minimum(2, "no").problem("👨‍👩‍👧") == "no")   // one character, however it is stored
    }
}

@MainActor @Suite struct ToastTests {
    let clock = ManualClock()
    final class Spoken { var words: [String] = [] }
    let spoken = Spoken()
    var center: ToastCenter { ToastCenter(clock: clock) { [spoken] in spoken.words.append($0) } }

    @Test func showsOneAfterTheOther() async {
        let center = center
        center.show("one")
        center.show("two")
        #expect(center.current?.message == "one" && spoken.words == ["one"])
        await clock.advance(3.9)
        #expect(center.current?.message == "one")
        await clock.advance(0.1)
        #expect(center.current?.message == "two" && spoken.words == ["one", "two"])
        await clock.advance(4)
        #expect(center.current == nil)
    }

    @Test func countsARepeatedMessageAndStartsItsTimeAgain() async {
        let center = center
        center.show("offline", tone: .error)
        center.show("next")
        await clock.advance(3)
        center.show("offline", tone: .error)
        center.show("next")
        #expect(center.current?.count == 2 && center.waiting.map(\.count) == [2])
        await clock.advance(3)
        #expect(center.current?.message == "offline")
        await clock.advance(1)
        #expect(center.current?.message == "next")
    }

    @Test func errorsGoFirstAndAreNeverLeftOut() {
        let center = center
        for i in 0..<8 { center.show("info \(i)") }
        center.show("error A", tone: .error)
        center.show("error B", tone: .error)
        #expect(center.current?.message == "info 0")
        #expect(center.waiting.map(\.message) == ["error A", "error B", "info 5", "info 6", "info 7"])
        for i in 0..<7 { center.show("error \(i)", tone: .error) }
        #expect(center.waiting.count == 9 && center.waiting.allSatisfy { $0.tone == .error })
    }

    @Test func aQuestionWaitsForItsAnswer() async throws {
        let center = center
        center.show("Archived", action: NoticeAction("Undo") {})
        await clock.advance(3600)
        let id = try #require(center.current?.id)
        center.show("next")
        center.dismiss(id)
        center.dismiss(id)                       // a second tap must not take away the next one
        #expect(center.current?.message == "next")
        center.dismiss()
        center.dismiss()
        #expect(center.current == nil)
    }

    @Test func everyUndoIsKept() {
        let center = center
        var undone: [String] = []
        for mail in ["A", "B"] { center.show("Archived", action: NoticeAction("Undo") { undone.append(mail) }) }
        for _ in 0..<2 {
            center.current?.action?.perform()
            center.dismiss()
        }
        #expect(undone == ["A", "B"] && center.current == nil)
    }

    @Test func anUndoThatHadToStepAsideIsNotCrowdedOut() {
        let center = center
        center.show("Archived", action: NoticeAction("Undo") {})
        center.show("failed", tone: .error)
        for i in 0..<6 { center.show("info \(i)") }
        #expect(center.waiting.map(\.message) == ["Archived", "info 2", "info 3", "info 4", "info 5"])
        for i in 0..<6 { center.show("Deleted \(i)", action: NoticeAction("Undo") {}) }
        #expect(center.waiting.count == 7 && center.waiting.allSatisfy { $0.action != nil })
    }

    @Test func anErrorDoesNotWaitForAnAnswer() async {
        let center = center
        center.show("Archived", action: NoticeAction("Undo") {})
        center.show("next")
        center.show("failed", tone: .error, action: NoticeAction("Retry") {})
        center.show("failed too", tone: .error)
        #expect(center.current?.message == "failed")     // the first error stays; it waits for an answer as well
        center.dismiss()
        await clock.advance(4)
        #expect(center.current?.message == "Archived" && center.waiting.map(\.message) == ["next"])
        await clock.advance(60)
        #expect(center.current?.action != nil)
    }

    @Test func timeStandsStillUnderAFinger() async {
        let center = center
        center.show("one")
        await clock.advance(3)
        center.hold()
        center.show("one")
        await clock.advance(60)
        #expect(center.current?.message == "one")
        center.release()
        await clock.advance(3.9)
        #expect(center.current != nil)
        await clock.advance(0.1)
        #expect(center.current == nil)
        center.release()
        #expect(center.current == nil)

        center.show("two")                       // swiped away; the next one has not been touched
        center.show("three")
        center.hold()
        center.dismiss()
        await clock.advance(3)
        center.show("three")
        await clock.advance(3.9)
        #expect(center.current?.count == 2)
        await clock.advance(0.1)
        #expect(center.current == nil)
    }

    @Test func longerTextStaysLonger() {
        #expect(ToastCenter.readingTime("Saved") == .seconds(4))
        #expect(ToastCenter.readingTime(String(repeating: "a", count: 90)) == .seconds(8))
        #expect(ToastCenter.readingTime(String(repeating: "a", count: 900)) == .seconds(12))
    }
}

@MainActor @Suite struct NameTests {
    @Test(arguments: [("Mali Saetang", "MS"), ("mali", "M"), ("José Ángel Núñez", "JN"), ("émile zola", "ÉZ"), ("Jean-Luc O'Neil", "JO"),
                      ("เกศินี วงศ์ไทย", "กว"), ("ไพลิน", "พ"), ("山田 太郎", "山"), ("김민수", "김"), ("  ", "?"), ("🙂", "?"),
                      ("Mali Saetang (Finance)", "MF"), ("ǆemal", "Ǆ"), ("ßen", "SS")])
    func initials(name: String, expected: String) {
        #expect(Avatar.initials(of: name) == expected)
    }

    @Test func theColorOfANameIsFixed() {
        #expect(Avatar.backdrop(of: "Mali Saetang") == RGBA(hex: "#7a3e6b"))
        #expect(Avatar.backdrop(of: "Jos\u{e9}") == Avatar.backdrop(of: "Jose\u{301}"))   // the same name, typed on another keyboard
        #expect(Set((0..<200).map { "\(Avatar.backdrop(of: "person \($0)"))" }).count == Avatar.backdrops.count)
    }

    @Test func badges() {
        #expect([-1, 0, 1, 99, 100].map(CountBadge.text) == [nil, nil, "1", "99", "99+"])
    }
}
