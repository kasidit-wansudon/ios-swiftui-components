import SwiftUI
import SwiftUIComponents

/// A small sign-up page that uses every component.
struct GalleryView: View {
    enum Page: Hashable { case account, inbox, team }

    private let posing: Bool
    @State private var page = Page.account
    @StateObject private var toasts = ToastCenter()
    @StateObject private var email: FieldModel
    @StateObject private var name: FieldModel
    @StateObject private var password: FieldModel
    @Themed private var palette

    /// `posing` fills the page for a picture.
    init(posing: Bool = false) {
        self.posing = posing
        _email = StateObject(wrappedValue: FieldModel(posing ? "mali@example" : "", rules: [.required(), .email()]))
        _name = StateObject(wrappedValue: FieldModel(posing ? "mali" : "", rules: [.required()]) { name in
            // Stands for a question to a server.
            try? await Task.sleep(for: .seconds(1))
            return name.lowercased() == "admin" ? "This name is taken" : nil
        })
        _password = StateObject(wrappedValue: FieldModel(rules: [.required(), .minimum(8, "Use at least 8 characters")]))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Banner("You are offline. Changes are sent later.", tone: .warning)
            FloatingField("Email", email)
            FloatingField("User name (\"admin\" is taken)", name)
            FloatingField("Password", password, isSecure: true)
            ActionButton("Create account") {
                guard await FieldModel.validate([email, name, password]) else { return }
                try? await Task.sleep(for: .seconds(1.5))
                toasts.show("Account created", tone: .success)
            }
            HStack {
                ActionButton("Archive", kind: .secondary) {
                    toasts.show("Archived", action: NoticeAction("Undo") { toasts.show("Back in the inbox") })
                }
                ActionButton("Delete", kind: .destructive) { toasts.show("Could not delete the message", tone: .error) }
            }
            HStack(spacing: 12) {
                Avatar("Mali Saetang")
                Avatar("เกศินี วงศ์ไทย")
                Avatar("José Ángel Núñez")
                Avatar("山田 太郎")
                Spacer()
                CountBadge(7)
                CountBadge(120)
            }
            HStack(spacing: 12) {
                Avatar("Loading")
                VStack(alignment: .leading) {
                    Text("A headline of usual length").font(.headline)
                    Text("Two lines of text that stand for the content while it is on its way from the server.").font(.subheadline)
                }
            }
            .skeleton(true)
            Spacer(minLength: 0)
        }
        .padding()
        .foregroundStyle(palette.text.color)
        .toasts(toasts)
        .safeAreaInset(edge: .bottom) {
            BadgedTabBar(selection: $page, items: [
                TabItem(.account, title: "Account", symbol: "person.crop.circle"),
                TabItem(.inbox, title: "Inbox", symbol: "tray", badge: 3),
                TabItem(.team, title: "Team", symbol: "person.3", badge: 128),
            ]) { _ in toasts.show("Tapped the open tab again") }
        }
        .background(palette.background.color)
        .onAppear {
            guard posing else { return }
            email.leave()
            toasts.show("Account created", tone: .success)
        }
    }
}
