# LidAwake

A lightweight, native macOS menu bar utility (**Swift + SwiftUI + AppKit**) that keeps your MacBook awake even when the display is dimmed to zero or the **lid is closed** — designed for long-running AI agent sessions, terminal builds, and background workloads, with **battery safety cutoff** and **remote alerts** (iPhone push via `ntfy`, Discord, and Telegram).

[![Latest Release](https://img.shields.io/github/v/release/LederyCore/MacBook-Auto-Background)](https://github.com/LederyCore/MacBook-Auto-Background/releases/latest)
[![Platform](https://img.shields.io/badge/macOS-13%2B%20(Apple%20Silicon%20%2F%20Intel)-blue)](#requirements)

---

## Features

- **Ultra-lightweight Menu Bar App (`LSUIElement = true`)**
  - Lives in the macOS menu bar with no Dock icon.
  - Clear SF Symbols ON/OFF indicator and optional compact remaining-time countdown right beside the icon (e.g., `1:29`).
- **Idle & Lid-Close Sleep Prevention**
  - Combines `IOKit.pwr_mgt` (`kIOPMAssertionTypePreventUserIdleSystemSleep`) with `pmset -a disablesleep 1/0`.
  - One-click **"Turn Display Off Now"** (`pmset displaysleepnow`) action to blank the screen while keeping the system awake.
- **Accurate Auto-Disable Timer**
  - Presets: **Indefinite / 30 min / 1 hr / 3 hr / 6 hr / Custom** (persisted via `@AppStorage`).
  - Live `endDate`-based countdown banner (`HH:MM:SS`) with quick **+30m**, **+1h**, and **Switch to Indefinite** buttons.
- **Battery Safety Cutoff & Pre-Warning**
  - Real-time monitoring via `IOKit.ps` (`IOPSNotificationCreateRunLoopSource`) + 30s fallback polling.
  - Configurable cutoff threshold slider (**5%–50%**, 5% steps, default **20%**) that only triggers while running on **Battery Power**.
  - Optional pre-warning alert (`+5% / +10% / +15%` above cutoff) with hysteresis and duplicate-alert suppression.
- **Remote Notifications (iPhone / Discord / Telegram)**
  - **ntfy (`ntfy.sh` or self-hosted)**: Instant iPhone push notifications with `Priority: high` and optional Bearer token.
  - **Discord Webhook**: Rich color-coded embeds with device name, battery %, power state, event details, and timestamp.
  - **Telegram Bot API**: Pure HTTPS delivery that works reliably even while the lid is closed.
  - Sends alerts **before** restoring `disablesleep 0` (bounded by a 4.5-second timeout) so notifications go out before network sleep.
  - All webhook URLs and tokens are stored locally in the **macOS Keychain**.
- **Launch at Login & Fail-Safe Protection**
  - Native `SMAppService.mainApp` integration synced with macOS Login Items.
  - Automatically releases `IOPMAssertion` and restores `pmset -a disablesleep 0` on normal quit (`applicationWillTerminate`) and `SIGINT`/`SIGTERM`.
  - Reads `pmset -g` on launch to sync with the actual OS `SleepDisabled` state (recovering safely if a previous session terminated unexpectedly).

---

## Requirements

- **macOS 13 (Ventura) or later**
- **Apple Silicon (`arm64`) and Intel (`x86_64`)** supported (Universal binary)
- No paid Apple Developer certificate required to build locally (uses ad-hoc signing)

---

## Installation

### Option 1: Download Pre-built App (Recommended)

1. Download `LidAwake-v1.1.0-macos-universal.zip` from the [Latest Release](https://github.com/LederyCore/MacBook-Auto-Background/releases/latest).
2. Unzip and move `LidAwake.app` into `/Applications/`.
3. Because the app is ad-hoc signed, on first launch either **Right-click → Open** or remove the quarantine attribute in Terminal:
   ```bash
   xattr -dr com.apple.quarantine /Applications/LidAwake.app
   open /Applications/LidAwake.app
   ```

### Option 2: Build from Source

Requires Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/LederyCore/MacBook-Auto-Background.git
cd MacBook-Auto-Background

# Run unit tests
swift test

# Build .app bundle for your Mac (add --universal for arm64 + x86_64)
./build_app.sh

# Build and install directly to /Applications (recommended for Launch at Login)
./build_app.sh --install
open /Applications/LidAwake.app
```

---

## Privilege & Security Model

Toggling macOS lid-close sleep (`pmset -a disablesleep 1/0`) requires root privileges. LidAwake handles this cleanly in two tiers:

1. **One-Time Least-Privilege Setup (Recommended)**
   - Inside the popover's **System & Permissions** section, clicking the setup button authenticates once and installs `/etc/sudoers.d/lidawake` (`0440`, `root:wheel`), validated via `visudo -cf` before placement.
   - The rule grants passwordless `sudo` **strictly and exclusively** to these two exact commands for your user:
     ```sudoers
     <username> ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1
     ```
   - Recommended so unattended background auto-disable (battery cutoff / timer expiration while the lid is closed) works without requiring an interactive prompt.
   - Can be removed at any time with one click from the app (or via `sudo rm -f /etc/sudoers.d/lidawake`).
2. **Admin Prompt Fallback**
   - If the sudoers rule is not installed, manual toggling falls back to the native macOS administrator authorization dialog (`osascript`).

> **Privacy**: LidAwake makes zero telemetry or analytics calls. Outbound network requests are sent **only** to the remote notification endpoints you explicitly configure (Discord / ntfy / Telegram), and all URLs/tokens are stored exclusively in your local macOS Keychain.

---

## Remote Notification Setup

Open the LidAwake popover → **Remote Notifications** → **Configure Channels...**

### iPhone Push via `ntfy` (Easiest)
1. Install the **ntfy** app on your iPhone and allow notifications.
2. Subscribe to a long, unguessable topic name (e.g., `macbook-lidawake-8k3p9v2x`).
   - *Note*: On the public `ntfy.sh` server, treat the topic name like a password, or use a self-hosted server with an Access Token.
3. In LidAwake, enable **ntfy**, enter `https://ntfy.sh/<your-secret-topic>` (and optional Bearer token), click **Save to Keychain**, and click **Send Test Notification**.

### Discord Webhook
1. In your Discord channel: **Edit Channel → Integrations → Webhooks → New Webhook → Copy Webhook URL**.
2. Enable **Discord**, paste the URL, save to Keychain, and send a test alert.

### Telegram Bot API
1. Create a bot via `@BotFather` to get a **Bot Token** (send `/start` to your bot once), and obtain your numeric **Chat ID**.
2. Enable **Telegram**, enter both fields, save to Keychain, and send a test alert.

---

## Verification Checklist

1. **Verify `SleepDisabled` toggling**:
   ```bash
   pmset -g | grep SleepDisabled
   # Expect 1 when ON, 0 when OFF
   ```
2. **Verify timer auto-disable**: Activate with a short custom duration (e.g., 1 min) and confirm the menu bar countdown, automatic disable on expiration, `SleepDisabled 0` restoration, and notifications.
3. **Verify battery cutoff**: Adjust the slider, restart the app to confirm persistence, and test on battery power when below threshold.
4. **Verify remote alerts**: Click **Send Test Notification** and confirm HTTP `200`/`204` success and receipt on your iPhone/Discord/Telegram.
5. **Verify Launch at Login**: Move `LidAwake.app` to `/Applications`, toggle Launch at Login ON, and confirm under **System Settings → General → Login Items**.
6. **Verify Fail-Safe on quit**: While ON, quit the app (or send `SIGTERM`) and verify `pmset -g | grep SleepDisabled` returns `0`.

---

## FAQ & Safety Notes

- **Why does "Turn Display Off Now" show the lock screen? Did it log me out?**  
  No — it does **not** log you out. `pmset displaysleepnow` turns the display off, which triggers the macOS **Lock Screen** if **System Settings → Lock Screen → Require password after screen saver begins or display is turned off** is set to *Immediately*. All terminal jobs, AI agent sessions, and background processes continue running uninterrupted behind the lock screen.
- **Thermal Warning**  
  Avoid placing your MacBook inside a closed bag, sleeve, or pouch while lid-close sleep prevention is active, as restricted airflow can cause overheating.
- **Language Support**  
  LidAwake automatically adapts to your macOS system language (**English** and **Korean**), and respects per-app language preferences in **System Settings → General → Language & Region**.

---

## Project Structure

```text
├── Package.swift                  # SwiftPM manifest (macOS 13+)
├── build_app.sh                   # Release & universal .app builder + ad-hoc signing
├── Resources/Info.plist           # LSUIElement = true bundle metadata
├── Sources/
│   ├── LidAwakeCore/              # Pure logic (pmset parser, time format, battery policy, ntfy RFC2047, sudoers)
│   └── LidAwake/                  # AppKit/SwiftUI menu bar app, IOKit, Keychain, SMAppService, URLSession
├── Tests/LidAwakeCoreTests/       # Unit tests for core logic
└── .github/workflows/release.yml  # Automated macOS CI test + universal release packaging
```
