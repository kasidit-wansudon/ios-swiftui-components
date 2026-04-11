# ios-swiftui-components

Production-ready reusable SwiftUI component library with full accessibility support, dark mode, and design token system.

## Components
- Button (primary, secondary, destructive, loading)
- TextField with floating label and validation
- Card / Sheet / Modal
- Toast / Alert / Banner
- NavigationBar custom
- TabBar with badge support
- SkeletonView loading states
- Chart views (line, bar, donut)
- Avatar, Badge, Tag

## Tech Stack
- Swift 5.10+
- iOS 16+
- SwiftUI
- Swift Charts (iOS 16+)
- AccessibilityKit (WCAG 2.1 compliance)

## Database Schema

```sql
CREATE TABLE design_tokens (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  name       TEXT NOT NULL UNIQUE,
  value      TEXT NOT NULL,
  type       TEXT NOT NULL, -- color, spacing, typography, radius
  updated_at INTEGER DEFAULT (unixepoch())
);
```

## API Reference

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET  | /api/v1/tokens | Get design tokens |
| PUT  | /api/v1/tokens/:name | Update design token |
| GET  | /api/v1/components | List available components |

## Quick Start
```bash
./init.sh
open Package.swift
```
