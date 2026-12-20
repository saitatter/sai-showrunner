<p align="center">
  <img src="docs/branding/showrunner-icon-mark.svg" alt="ShowRunner" width="120">
</p>

<h1 align="center">ShowRunner</h1>

<p align="center">
  <strong>All-in-one live production workspace for streamers and creators.</strong><br>
  Automate your show visually, manage multi-platform chat, build custom OBS overlays, and control your stream — locally on Windows, macOS, and Linux.
</p>

<p align="center">
  <a href="https://github.com/saitatter/sai-showrunner/actions/workflows/ci.yml">
    <img src="https://github.com/saitatter/sai-showrunner/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI">
  </a>
  <a href="https://github.com/saitatter/sai-showrunner/actions/workflows/desktop-packages.yml">
    <img src="https://github.com/saitatter/sai-showrunner/actions/workflows/desktop-packages.yml/badge.svg?branch=main" alt="Desktop Packages">
  </a>
  <a href="https://github.com/saitatter/sai-showrunner/releases">
    <img src="https://img.shields.io/github/v/release/saitatter/sai-showrunner?include_prereleases&label=release&color=7c3aed" alt="Latest Release">
  </a>
  <img src="https://img.shields.io/badge/platforms-Windows%20%7C%20macOS%20%7C%20Linux-2563eb" alt="Platforms">
  <a href="LICENSE.md">
    <img src="https://img.shields.io/badge/license-AGPL--3.0-16a34a" alt="License: AGPL-3.0">
  </a>
</p>

<p align="center">
  <a href="https://github.com/saitatter/sai-showrunner/releases"><strong>Download Latest Release</strong></a> ·
  <a href="CHANGELOG.md">What's New</a> ·
  <a href="docs/README.md">Documentation</a>
</p>

<p align="center">
  <img src="docs/screenshots/automation-graph.png" alt="ShowRunner visual automation graph editor" width="100%">
</p>

---

## Why ShowRunner?

Instead of juggling separate bots, overlay websites, chat clients, and scene scripts, ShowRunner brings your entire live production into one fast, local-first desktop app:

- **Visual Automation Graphs** — Connect triggers, actions, conditions, loops, timers, cron schedules, and reusable subgraphs on a clean node canvas with live execution feedback and queues.
- **Unified Multi-Platform Chat** — Read, moderate, and reply across **Twitch**, **YouTube**, and **Kick** in one place, complete with managed chat commands, cooldowns, role permissions, quotes, and an OBS Chat Dock.
- **Custom OBS Overlays & Shader Effects** — Design browser-source overlays directly inside ShowRunner with drag-and-drop widgets, live alerts, unified Chat Feeds, and a visual WebGL Shader Graph editor.
- **Stream Plans & Profiles** — Structure your broadcast into repeatable segments (*Starting Soon*, *Live*, *BRB*, *Ending*) with automatic transitions and per-show profiles.
- **Fast Local Data & Privacy** — Viewer Data, Quotes, Command Counters, and plugin state live locally in fast SQLite databases on your machine, with OS-encrypted credentials and portable backups.
- **Hardware, Audio & Remote Control** — Control OBS Studio, route sounds and Text-to-Speech, trigger smart lights (Hue, Elgato, Govee, LIFX, Twinkly, Kasa, Wyze), read Bluetooth heart-rate monitors, and control your stream from a remote dashboard.

---

## Inside the App

### Visual Automation Graphs
Build stream reactions without writing boilerplate code. Filter nodes by **Triggers**, **Actions**, or **Flow**, connect typed ports, inspect live runs, and queue alerts cleanly so nothing overlaps.

![Automation graph editor](docs/screenshots/automation-graph.png)

### OBS Overlay Editor & Live Widgets
Design 1080p, 1440p, 4K, or vertical overlays with labels, progress bars, leaderboards, alerts, emote bouncers, unified Chat Feeds, and WebGL shader layers — then copy the Browser Source URL straight into OBS.

![Overlay editor](docs/screenshots/overlay-editor.png)

### Twitch, YouTube & Kick Production Controls
Sign in with broadcaster and bot accounts, manage Twitch channel points, polls, predictions, moderation, and Guest Star, or run unified chat and moderation across Twitch, YouTube, and Kick.

![Twitch workspace](docs/screenshots/twitch-workspace.png)

### Stream Plans & Show Rundowns
Organize every broadcast into ordered segments with automatic **On Activate** and **On Deactivate** flows so scene changes, banners, and alerts happen on cue.

![Stream Plan editor](docs/screenshots/stream-plans.png)

### Viewer Data, Quotes & Variables
Track points, counters, quotes, and custom per-viewer variables across platforms with instant local SQLite queries and zero cloud lock-in.

![Viewer variables workspace](docs/screenshots/viewer-data.png)

---

## Download & Install

Grab the latest build from the **[Releases page](https://github.com/saitatter/sai-showrunner/releases)**:

| Platform | Available Packages |
| --- | --- |
| **Windows** | Portable ZIP (unsigned) |
| **macOS** | Apple Silicon (`arm64`) & Intel (`x64`) `.pkg` installers and portable ZIPs |
| **Linux** | `x64` `.deb` installer and portable `.tar.gz` archive |

> See [platform notes & requirements](docs/versioning-policy.md) for Linux runtime libraries, unsigned macOS launch instructions, and features that are currently Windows-only.

---

## Documentation & Feature Guides

- [Chat, Commands & OBS Dock](docs/chat-and-commands.md)
- [Viewer Data & SQLite Storage](docs/viewer-data.md)
- [Heart Rate Monitors](docs/heart-rate.md)
- [Feature Status & Streamer.bot Comparison](docs/streamerbot-comparison.md)
- [Full Documentation Index](docs/README.md)

---

<details>
<summary><strong>For Developers & Contributors</strong></summary>

### Prerequisites
- Flutter **3.47.7** / Dart **3.13.5**
- Node.js **22** / Yarn **4.1.0** (committed via `.yarn/releases/`)
- On Windows: Visual Studio **Desktop development with C++** + Windows SDK

### Run locally

```powershell
node .yarn/releases/yarn-4.1.0.cjs install --immutable
node .yarn/releases/yarn-4.1.0.cjs overlay:build
Push-Location packages/showrunner-flutter
flutter pub get --enforce-lockfile
flutter run -d windows
Pop-Location
```

### Verify locally (same gates as CI)

```powershell
./scripts/ci-check.ps1
# Add native integration & visual checks when changing desktop UI/layout:
./scripts/ci-check.ps1 -Integration -Visual
```

### Repository layout

| Path | Purpose |
| --- | --- |
| `packages/showrunner-flutter` | Desktop application, graph runtime, SQLite persistence, and Dart plugins |
| `packages/showrunner-obs-overlay` | OBS Browser Source renderer and Chat Dock |
| `libs/showrunner-*` | Shared overlay protocol contracts, widget loader, and schema helpers |
| `plugins/*/overlay`, `plugins/*/shared` | Browser overlay widgets and shared styles |
| `scripts`, `tools` | CI verification, packaging, and release tooling |
| `docs` | Architecture, guides, ADRs, screenshots, and release notes |

See [AGENTS.md](AGENTS.md), [architecture](docs/architecture.md), [testing](docs/testing.md), and [first-party plugin layout](packages/showrunner-flutter/lib/plugins/README.md).

</details>

---

ShowRunner builds upon [CastMate](https://github.com/LordTocs/CastMate) with its own Flutter desktop runtime and uses [sai_nodes](https://github.com/saitatter/sai_nodes) for visual graph and shader editing. Licensed under [AGPL-3.0](LICENSE.md); see [dependency provenance](docs/dependency-provenance.md) for upstream notices.
