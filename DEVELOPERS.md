# ShowRunner developer notes

[AGENTS.md](AGENTS.md) holds the working rules, [architecture](docs/architecture.md)
the ownership boundaries and [testing](docs/testing.md) the full check matrix.

## Setup

Use Flutter 3.47.7 / Dart 3.13.5, Node 22 and Yarn 4.1.0. Node and Yarn build the OBS
browser overlay and run the repository tools. Windows builds also need `nuget.exe` on
`PATH` for the text-to-speech plugin.

```powershell
corepack enable
yarn install --immutable
Push-Location packages/showrunner-flutter
flutter pub get --enforce-lockfile
flutter run -d windows
Pop-Location
```

Build an unsigned Windows archive with
`.\scripts\package-flutter-windows.ps1 -Version <version>`. Other platforms and
installers are described in the [versioning policy](docs/versioning-policy.md).

## Layout

| Path | Contents |
| --- | --- |
| `packages/showrunner-flutter/lib/app` | Startup, window, navigation and commands |
| `packages/showrunner-flutter/lib/features` | Workspaces and dialogs |
| `packages/showrunner-flutter/lib/graph` | Automation documents, editor, compiler and VM |
| `packages/showrunner-flutter/lib/plugins` | Provider contracts, runtimes and plugin pages |
| `packages/showrunner-flutter/lib/runtime` | Expressions, profiles, queues, chat and traces |
| `packages/showrunner-flutter/lib/persistence` | Typed stores, transactions and backups |
| `packages/showrunner-flutter/lib/schema` | Identifiers, resources and field declarations |
| `packages/showrunner-obs-overlay` | Browser-source page and chat dock served to OBS |
| `libs/showrunner-overlay-*` | Overlay widget contract, loader and code generator |
| `plugins/*/overlay` | Overlay widgets grouped by plugin |
| `tools`, `scripts` | Generators, checks, packaging and release tooling |

## Checks

```powershell
.\scripts\ci-check.ps1                       # required before pushing
.\scripts\ci-check.ps1 -Integration -Visual  # native, layout or font changes
```

## References

- [OBS WebSocket Protocol](https://github.com/obsproject/obs-websocket/blob/master/docs/generated/protocol.md)
- [Twitch Authentication](https://dev.twitch.tv/docs/authentication)
- [Twitch API](https://dev.twitch.tv/docs/api/)
