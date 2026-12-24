# Versioning and releases

## Local preparation + manual Release workflow

Release commits and tags are prepared **locally** (never pushed by a PAT from GitHub
Actions), and **Release** is triggered manually from GitHub Actions on **main** to
build, smoke-test and publish every platform package using only `github.token`.
Pushes and PR merges run CI only; they never tag, change versions or publish.

| Input | Behavior |
| --- | --- |
| version (empty) | On normal runs, uses the prepared `vX.Y.Z` tag at `main` HEAD; on `dry_run`, derives the next version from conventional commits |
| version | Explicit `X.Y.Z` or `X.Y.Z-beta.N` (without `v`), matching an already-pushed tag `vX.Y.Z` on `main` (or requested preview version on `dry_run`) |
| dry_run | Preview version and Unreleased notes only; no commits, tags or releases |
| backfill_version | Validate and rebuild available desktop assets from an existing published Flutter tag; preserve release/prerelease/latest state |

Docs, CI, refactor, build and chore commits alone do not automatically release.
An explicit version can release maintenance work. A release must advance reachable
published versions, include meaningful Unreleased notes and keep root package,
Flutter pubspec and updater fallback versions aligned. The Flutter build number
increments independently. No tag is moved or replaced.

Local preparation (run when authorized to cut a release):

```powershell
node tools/release/prepare.mjs --check
node tools/release/prepare.mjs --notes .tmp/release-notes.md
git add CHANGELOG.md docs/release-summaries.json package.json packages/showrunner-flutter/pubspec.yaml packages/showrunner-flutter/lib/services/update_check_service.dart
git commit -m "chore(release): X.Y.Z"
git tag -a "vX.Y.Z" -m "vX.Y.Z"
git push --atomic origin main "refs/tags/vX.Y.Z"
gh workflow run release.yml --ref main
```

`prepare.mjs` updates `package.json`, Flutter `pubspec.yaml`, updater fallback,
`CHANGELOG.md` and `docs/release-summaries.json` together, freezing the editorial
summary under the chosen tag. The **Release** workflow validates the prepared tag
on `main`, checks for completed successful push CI on `main` for that exact commit
(or runs the same reusable CI gates if absent), creates a **draft** GitHub release
using `github.token`, builds and smoke-tests all desktop packages, formats the
[release description](release-notes.md) with banner and commit credits, and
publishes the release once every platform succeeds.

The GitHub release starts as a **draft**. Windows packaging checks the bundled
YouTube client, builds the browser overlay, validates the unsigned bundle, and runs
isolated application and updater install/rollback smokes. Only successful packaging, startup proofs and asset uploads on every supported
platform publish it. Prereleases are never marked Latest. Stable releases become
Latest only after the package is present. A failed build leaves a draft for
inspection; it does not publish an incomplete release. Windows packages are
deliberately distributed without an Authenticode signature.

Backfill never rewrites tags, bumps versions or changes an existing release's
publication state. It rejects the old Electron tags and mismatched version files.
Rebuilding an existing asset is explicit and replaces that asset only after a new
validated package has passed. A draft remains a draft during backfill; publishing a
recovered draft is a separate explicit operator action.

## Repository configuration

Set this as a repository secret, or release-environment secret where applicable:

- `SHOWRUNNER_YOUTUBE_CLIENT_SECRET`: optional companion to the bundled OAuth client.

Set `SHOWRUNNER_YOUTUBE_CLIENT_ID` as a repository variable.
No `RELEASE_TOKEN` PAT is needed because release commits and tags are prepared and
pushed locally before triggering the manual **Release** workflow; Actions only uses
its built-in `github.token`. The environment named `release` may impose approvals;
workflow code must not bypass those rules. Do not expose credentials to pull-request jobs.

Preview, PR CI and public packaging do not need signing secrets or PATs.
`Windows release proof` runs manually on trusted main and uploads an unsigned
test archive without creating a GitHub release. Both workflows run application
and updater install/rollback smokes. The optional local signing helper and its
isolated self-signed CI fixture remain separately tested; public artifacts never
use that test certificate.

## Contribution and merge policy

Keep concise user-facing entries under Features, Fixes, Refactors, Docs or CI & Build
in CHANGELOG.md's Unreleased section. Keep published sections intact. Conventional
commits select the version; curated changelog entries describe the user impact.
Use Fixes and Refactors for functionality that existed before the current feature work.
Corrections made while implementing a new unreleased feature stay in its Features
entry; do not publish implementation iterations as separate release fixes.
Prefer rebase-and-merge for independent commits, or a meaningful conventional
squash title for a single logical change. Do not hide breaking changes in a generic
merge title. Never reset user data to make a schema change or upgrade pass.

Desktop release packaging now covers:

| Platform | Installer | Portable | Package proof host |
| --- | --- | --- | --- |
| Windows x64 | Inno Setup `-setup.exe` | Existing ZIP with `--portable` | Windows |
| macOS 13+ Apple Silicon | `.pkg` | ZIP containing `.app` and `ShowRunner Portable.command` | macOS ARM64 |
| macOS 13+ Intel | `.pkg` | ZIP containing `.app` and `ShowRunner Portable.command` | macOS ARM64, executing x64 through Rosetta |
| Linux x64, Ubuntu 24.04-compatible desktop | `.deb` | `tar.gz` with `ShowRunner Portable.sh` | Ubuntu 24.04/X11 |

`Desktop packages` runs installer, portable, encrypted-settings restart and
portable data-directory proofs for Linux on isolated PR/push runners; macOS runs
the same proofs only in the Release workflow. Publishing stays
manual: the Release workflow keeps the release draft until Windows and every
macOS/Linux package job pass. A failing platform cannot publish an incomplete
release. Each native platform supplies a SHA-256 manifest. Native packaging uses Python
3.12+ and the supported Flutter/Node/Yarn versions; the checked-in package tool
can build locally, while installer smoke deliberately requires disposable CI. Backfill retains the
existing release state; historical tags only build targets present in that tag.

macOS builds select the target CPU explicitly (`--arch arm64` or `--arch x64`)
and verify the resulting Mach-O architecture before packaging. The x64 release job
runs the actual Intel executable through Rosetta, including installed/portable
workflows and encrypted-settings restart. This validates x64 execution and
packaging; physical Intel graphics drivers remain an unverified hardware boundary.

macOS packages use ad-hoc application signing and an unsigned installer, without
Apple Developer ID/notarization. Gatekeeper therefore requires the user's local
approval; this is not an Apple-trusted distribution. Linux desktop uses the supported SDK's default native renderer;
the OBS browser renderer remains TypeScript/WebGL. Linux requires GTK3, libmpv2,
libsecret, AppIndicator and an unlocked Secret Service keyring, including for the
portable archive. These archives bundle the application, not a complete OS.
Portable launchers store data beside the extracted app; installed macOS uses
`~/Library/Application Support/ShowRunner/user`, and Linux uses
`$XDG_DATA_HOME/ShowRunner/user` or `~/.local/share/ShowRunner/user`.
`SHOWRUNNER_USER_DIR` still overrides all defaults.

Windows keeps DPAPI. macOS/Linux persist authenticated ciphertext with an AES-256
key held by Keychain/Secret Service; credentials stay bound to the OS account even
when using a portable archive. Missing/unavailable keys fail visibly without
replacing data or falling back to plaintext. OAuth launches the platform browser.
Automatic update installation, global input hooks/simulation, Windows output-device
routing and Windows TTS-file synthesis remain Windows-only; macOS/Linux updates use these download packages.
Android and container distributions are not part of this release pipeline.
