<p align="center">
  <img src="docs/screenshots/app-icon.png" width="96" alt="GrokUsage icon" />
</p>

<h1 align="center">GrokUsage</h1>

<p align="center">
  <strong>Weekly SuperGrok usage on your Mac menu bar — and on the desktop.</strong><br/>
  Native SwiftUI · Live billing from the Grok CLI · Home Screen widgets
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-black?style=flat-square" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6" />
  <img src="https://img.shields.io/badge/Xcode-16%2B-blue?style=flat-square&logo=xcode&logoColor=white" alt="Xcode 16+" />
  <img src="https://img.shields.io/badge/license-MIT-green?style=flat-square" alt="MIT" />
</p>

<p align="center">
  <img src="docs/screenshots/hero-banner.png" width="920" alt="GrokUsage menu bar popover and widget" />
</p>

---

## Why GrokUsage?

SuperGrok shares one weekly pool across Imagine, Chat, Voice, Grok Bot, Grok Build, Cursor, and more. Checking Settings → Usage in the browser works — until you want that number **always visible**.

GrokUsage keeps the real weekly % next to your clock, with a liquid-glass popover and WidgetKit cards that stay in sync.

| Menu bar | Desktop widgets |
| --- | --- |
| One click for the full breakdown | Small · Medium · Large |
| Refresh + Settings in the header | Live timeline from the same cache |
| Alerts when you cross a threshold | Large widget has a refresh button |

<p align="center">
  <img src="docs/screenshots/widget-trio.png" width="920" alt="Small, medium, and large GrokUsage widgets" />
</p>

---

## Features

- **Live SuperGrok usage** from the same billing API the Grok CLI uses  
  `GET https://cli-chat-proxy.grok.com/v1/billing?format=credits`
- **Menu bar extra** with Usage / Details tabs, segmented bar, and category list
- **WidgetKit** small, medium, and large — glass material, countdown, legend
- **Auth via `grok login`** — reads `~/.grok/auth.json` (optional bearer override in Settings)
- **App Group + Keychain** so the app and widgets share the last snapshot
- **Launch at login**, refresh intervals, and local threshold alerts

<p align="center">
  <img src="docs/screenshots/menu-bar-popover.png" width="420" alt="Menu bar popover" />
  &nbsp;
  <img src="docs/screenshots/widget-glass.png" width="420" alt="Medium widget on the desktop" />
</p>

---

## Quick start

### 1. Sign in with the Grok CLI

```bash
grok login
```

That writes your OIDC session to `~/.grok/auth.json`. GrokUsage reads the `auth.x.ai` entry from there.

### 2. Open in Xcode

1. Install **Xcode 16+**
2. Open `GrokUsage.xcodeproj`
3. Select your **Team** on targets `GrokUsage` and `GrokUsageWidget`
4. Confirm App Group `group.com.grokusage.shared` on both targets
5. Run the **GrokUsage** scheme

The app is a menu bar agent (`LSUIElement`) — no Dock icon. Look near the clock.

### 3. Add widgets

Right-click the desktop → **Edit Widgets** → search **Grok Usage**.

---

## How live data works

```text
grok login  →  ~/.grok/auth.json
                    ↓
            GrokUsage (menu bar)
                    ↓
   cli-chat-proxy.grok.com/v1/billing?format=credits
                    ↓
         App Group cache  →  Widgets
```

Headers sent (same family as the official CLI):

```http
Authorization: Bearer <token>
X-XAI-Token-Auth: xai-grok-cli
x-userid: <user_id>
```

Mapped fields:

| API field | UI |
| --- | --- |
| `config.creditUsagePercent` | Total % used |
| `config.currentPeriod.end` | Reset countdown |
| `config.productUsage[]` | Imagine, Bot, Build, Chat, Voice, Cursor, … |

> This billing route is what the Grok Build CLI uses for `/usage`. It is not a documented public Management API and may change when the CLI changes.

---

## Settings

Open **Settings** from the gear in the popover (⌘, when the window is key).

- Refresh interval (5 / 15 / 30 / 60 minutes)
- Menu bar style (icon · icon + % · ring)
- Launch at login
- Usage alerts (warn / critical thresholds)
- Optional bearer token override (normally filled from `grok login`)

---

## Project layout

```text
GrokUsage/                 Menu bar app, settings, popover
GrokUsageWidget/           WidgetKit extension + timeline
Shared/
  Models/                  WeeklyUsage, settings, snapshots
  Providers/               Live billing client + decoder
  Cache/                   App Group file + defaults cache
  Security/                Keychain session / bearer
  Views/                   Bars, rings, legends, chrome
  Theme/                   Palette + glass helpers
docs/screenshots/          README demos
```

---

## Requirements

- macOS 14+
- Xcode 16+
- Apple Developer Team (for App Group + Keychain sharing)
- [Grok CLI](https://grok.com) login on the same Mac (`grok login`)

---

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| “Could not read ~/.grok/auth.json” | Run `grok login`, then Refresh Now |
| Widget stuck on old numbers | Remove the widget and add it again; open the menu bar app once |
| Widgets don’t match the popover | Confirm App Group `group.com.grokusage.shared` is signed on both targets |
| Session expired | `grok login` again — tokens refresh with the CLI |

---

## Privacy

- Tokens stay on your Mac (Keychain + local App Group cache)
- Network calls go only to `cli-chat-proxy.grok.com` for billing
- No analytics SDK, no third-party trackers

---

## License

MIT — see [`LICENSE`](LICENSE) if present, or use freely with attribution appreciated.

---

<p align="center">
  Made for people who live in the menu bar.<br/>
  <sub>Not affiliated with xAI. Grok® and SuperGrok are trademarks of their respective owners.</sub>
</p>
