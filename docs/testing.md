# Testing

Use Flutter 3.47.7 / Dart 3.13.5, Node 22 and Yarn 4.1.0. Install the committed
lockfiles. Tests and smokes must use temporary application data; live settings,
OBS profiles and credentials are never disposable fixtures.

## Native package proof

`Desktop packages` builds Linux x64 for PRs and `main` through
`.github/actions/package-desktop`, with separate build and verification steps. The
Release workflow uses the same action for Linux x64 and macOS Intel/Apple Silicon.
macOS is not checked before a release, because hosted macOS runners were repeatedly
not assigned to PR and push jobs. Each build produces installer and
portable artifacts and SHA-256 manifests. `tools/release/smoke-desktop.py` refuses
installation outside disposable GitHub Actions hosts: it installs the actual
package, extracts the portable archive, runs startup/first-run/automation/workflow/
profile/integration/overlay scenarios, restarts with the same encrypted settings
and checks portable data placement. Linux proof runs in an isolated D-Bus/Xvfb
session with an unlocked temporary keyring; normal users need an unlocked desktop
keyring. Proof artifacts do not create tags or GitHub releases.

Both macOS release jobs use Apple Silicon hosts. The x64 job explicitly cross-builds the
Intel executable, checks its Mach-O CPU architecture, and executes the same full
installer/portable scenarios through Rosetta. This avoids the Intel hosted VM
graphics path after repeated verification-stage timeouts; GitHub also tracks
[Intel VM Metal hangs](https://github.com/actions/runner-images/issues/14836).
The missing Intel job logs do not establish that upstream issue as our exact
cause. Rosetta proof does not establish physical Intel graphics-driver coverage.

Linux shutdown temporarily retains the GTK renderer widget tree until the owned
Flutter engine has stopped. The remaining view/renderer lifetime gap is reproduced
by the [upstream regression test](https://github.com/flutter/flutter/pull/193533#issuecomment-6860001587)
on current Flutter, despite the earlier [#188659](https://github.com/flutter/flutter/issues/188659)
fix already being in 3.47.7. Track [PR #193533](https://github.com/flutter/flutter/pull/193533)
for FlView/OpenGL/Subsurface lifetime and [issue #196545](https://github.com/flutter/flutter/issues/196545)
with [PR #196546](https://github.com/flutter/flutter/pull/196546) for the complementary
software-renderer defect. The software regression crashes before its fix, passes
100 repetitions afterward, and passes with all 862 Linux engine unit tests.

Remove only the extra renderer retention (`retain_widget_tree` and
`retained_widgets`) after the supported SDK's compiled engine contains the relevant
upstream fixes. Then rerun installed/portable shutdown, encrypted-settings restart
and portable-location proof with both OpenGL and software rendering, without that
retention. Keep normal owned engine/window shutdown. An upstream issue being closed
alone is insufficient. The packaged proof requires the scenario marker and a zero
process exit; a native abort after a successful scenario still fails CI.

Cipher fixtures inject a temporary keyring and verify concurrent owners share
one OS key, ciphertext authentication, relocation with the same keyring and
visible failure without replacing a missing key or unsupported metadata. Native
package tests establish executable startup and local workflows, not hardware BLE,
provider permissions, macOS notarization or Windows-only audio/TTS feature parity.

## Baseline and behavior contracts

The overlay generator passes the Flutter package language version from its
`pubspec.yaml` SDK constraint explicitly to `dart format`. Fresh-checkout
generation before `flutter pub get` and generation with an existing package
configuration must leave the same committed output; the Windows CI drift gate
runs before dependency resolution and covers this boundary.

Overlay protocol fixtures are shared verbatim by Dart
`test/plugins/overlays/overlay_protocol_test.dart` and TypeScript
`tools/overlay_registry/protocol.test.mjs`. Loopback peer/bridge tests cover
pending-call limits and expiry, duplicate IDs, late responses/results, join limits
and disposal during resource lookup. HTTP fixtures cover concurrent starts,
stop during startup and continuation after handler removal, shutdown or timeout.
Browser transport fixtures cover handshake deadlines, secure WebSocket selection,
binary/malformed/oversized frames, send-buffer saturation and timer cleanup.
These fixtures prove transport behavior, not LAN authentication, private-field
projection, live OBS rendering or GPU compatibility.

`node tools/overlay_registry/transport-browser-smoke.mjs` (after `overlay:build`)
launches an isolated Dart bridge and real Chromium. It proves fragment-to-session
bootstrap, an HttpOnly cookie, same-overlay config, foreign-overlay denial,
versioned WebSocket config/RPC delivery and shutdown. The host uses synthetic data
and an ephemeral secret; raw manifests and reports stay under `.tmp/protocols`.
The token persistence fixture verifies concurrent owners retain one encrypted-store
secret, public settings exclude it, and malformed stored secrets are preserved.
This is loopback evidence, not live OBS or untrusted-network/cloud identity proof.

Projection fixtures verify installed widget field declarations, selected shader
paths and leaderboard columns, deny unrelated widget/state access, redact credential
keys/local paths and bound cyclic public values. The real transport browser fixture
renders a synthetic leaderboard name/score while proving an unselected private
column is absent from both the RPC response and DOM. Repository/peer probes verify
numeric merge order, bounded provider prefixes and rejection before private reads.

Shader verification exports immutable node/starter GLSL fixtures; see
[Browser shaders and audio](#browser-shaders-and-audio). Typed input tests cover finite
float/vector values, uniform/source ceilings, device/pixel bounds and queued callbacks
after disposal. Browser DOM smoke also verifies same-ID widget type replacement. These
are Chromium renderer proofs, not live OBS/CEF or hardware-driver guarantees.

Remote fixtures exercise version/resource/replay rejection, blocked native send
expiry, private dashboard-field omission, document budgets, malformed SDP before
native allocation and the 65th subscription denial. Gated resource, socket and peer
factories prove shutdown awaits accepted work without resurrecting a session;
a native offer released only by peer close covers teardown ordering. Overlapping
manager connects keep the newest owner and observe asynchronous SDP failures.
Rejected dashboard updates retain the displayed valid document and report an
error. These fake-transport tests do not establish external PubSub sender
attestation, NAT traversal, real WebRTC pairing or live provider permissions.

Regenerate the lexical inventory with
`node tools/audit-baseline.mjs .tmp/audit-global/inventory.json`. It records HEAD,
status, environment, lockfile hashes, source/test domains, largest files,
registration/listener/timer/server candidates and import cycles. Dart parts are
collapsed; unresolved package aliases and native includes are excluded. Static sites
include tests and generated code and do not count live handles. Contract inventories
remain the authority for plugins, actions and triggers. Large files are findings, not
grounds for a rewrite. Raw outputs belong in ignored `.tmp` directories.

| Contract surface | Existing characterization fixtures | Remaining proof boundary |
| --- | --- | --- |
| Shell startup, wizard, dirty/save/cancel, restart and tray/close | `test/app/app_lifecycle_coordinator_test.dart`, `integration_test/application/first_run_setup_test.dart`, `document_lifecycle_test.dart`, `document_edit_save_close_test.dart` | 1024x640 wizard is covered by the native fixture; OS tray interaction remains a manual boundary |
| Immutable graph authoring, history, subgraphs, shader semantics | `test/graph/`, `test/plugins/overlays/shader_graph_controller_test.dart`, `integration_test/visual/editor_workflows_test.dart`, `shader_workflows_test.dart` | Frozen Electron catalog remains diagnostic |
| Execution equivalence, branches/loops, cancellation, nested errors and traces | `test/graph/automation_execution_test.dart`, `test/runtime/execution_trace_test.dart`, `integration_test/runtime/runtime_workflows_test.dart` | External action side effects require live credentials |
| Queues, profiles and serial Stream Plan transitions | `test/runtime/action_queue_test.dart`, `profile_runtime_test.dart`, `test/plugins/stream_plans/stream_plan_test.dart`, `integration_test/resources/queue_lifecycle_test.dart` | Real provider delivery remains opt-in |
| Plugin availability, start/stop and reconnect | `test/plugins/registry/plugin_registry_test.dart`, `integration_test/plugins/provider_lifecycle_test.dart` | Enable/disable gates invocation; it does not promise worker stop/start on each toggle |
| Unsupported/invalid data, atomic writes, secret separation, junctions | `test/persistence/persistence_safety_test.dart`, `atomic_file_test.dart`, `secret_settings_store_test.dart` | Deterministic abrupt process exit is covered at journal checkpoints; hardware power loss and hostile ancestor replacement during syscalls remain outside the proof |
| Overlay/remote assets, RPC, ACL, shader rendering | `test/plugins/overlays/websocket_bridge_test.dart`, `test/plugins/remote/dashboard_host_test.dart`, `tools/overlay_registry/browser-smoke.mjs` | See architecture trust review for unresolved LAN capabilities and quotas |
| Chat priority/cooldowns/counters, identity scoping and private/public isolation | `test/features/chat/`, `integration_test/application/chat_workspaces_test.dart` | Twitch whispers and YouTube privileges still require account validation |
| Unsigned packaging, startup and updater rollback | `test/features/support/update_install_service_test.dart`, `scripts/smoke-flutter-windows.ps1`, release dry-run | Publishing remains a separate manually authorized operation |

Keep this matrix tied to executable fixtures. Add a missing behavior test before
changing its implementation; do not duplicate an equivalent suite or mark an
untested access path as a confirmed vulnerability.

## Application composition and lifecycle contracts

Platform bootstrap remains in `main.dart`; application models have explicit owners
described in the [ownership matrix](architecture.md#dependency-and-lifecycle-ownership).

| Contract | Evidence |
| --- | --- |
| Validated immutable settings snapshots, safe unknown-ID omission, ordered early navigation, coalesced writes and failure recovery | `test/app/workspace_navigation_controller_test.dart`; atomic settings patches preserve other preferences |
| Save All, save/discard/cancel, revision and document-identity checks, pending modal cancellation | `test/app/document_session_coordinator_test.dart`; real repository round trips plus injected blocked writers |
| Root owner restoration and awaited, repeatable shutdown; isolated Stream Plan state | `test/app/application_controller_test.dart`, `services_test.dart` |
| Dependency order, shutdown during blocked start, failed-start cleanup and continued cleanup after failures | `test/app/application_runtime_test.dart`, service tests and `test/plugins/registry/plugin_registry_test.dart`; failed start releases a real loopback listener |
| Active action cancellation, retained pending queue work and no live gap timer after close | `test/runtime/automation_queue_manager_test.dart`; widget binding rejects leaked timers |
| Variable writes finish before registry/notifier shutdown, late edits are rejected | `test/plugins/variables/variable_runtime_test.dart` holds a real resource transaction lock and verifies both persisted value and registry state |
| Event writes finish before the event hub closes | `test/persistence/viewer_data_sync_test.dart` blocks a real SQLite write transaction |
| Tray initialization/close race and exactly one icon destruction | `test/app/tray_test.dart` mocks the platform method channel; this is not a claim about manual OS tray interaction |
| Cancelled document/profile guards and hide-to-tray keep services alive; duplicate close is guarded; timeout leaves the window open and teardown running | `test/app/window_close_coordinator_test.dart` |
| Command routing follows the visible workspace and runtime availability | `test/app/app_command_registrar_test.dart`; the hidden-graph run probe failed against the original registrar before the guard was added |
| All stable workspace IDs and resource document builders remain registered | `test/app/workspace_registry_test.dart`; product evidence points to the feature-owned builder files |

Native application fixtures adopt an explicit `ApplicationController` and register
its awaited shutdown after the directory-cleanup callback, so teardown's reverse
order finishes owned I/O before fixture deletion. Restart fixtures unmount and await that owner before rebuilding;
navigation assertions explicitly flush debounced writes before reading settings.
Fixed sleeps and retrying directory deletion do not establish lifecycle completion.

Native acceptance retains `creation_lifecycle`, `document_edit_save_close`, both
first-run fixtures (including 1024x640), resource/queue/profile/provider workflows,
chat, shader/editor workflows and the complete workspace catalog. The catalog
continues to scroll the lazy sidebar both down and back up before selection.

## Plugin composition and provider lifecycle contracts

Canonical resource declarations live with providers; Flutter editor ownership is
preflighted.

| Behavior | Executable proof |
| --- | --- |
| Atomic pack registration, factory identity/version, required/optional dependency order, cycles and resource/editor ownership | `test/plugins/registry/plugin_registration_test.dart`, `plugin_registry_test.dart` |
| Persisted enable transactions, concurrent toggles, rollback, skipped/failed startup and reverse teardown | `test/plugins/registry/plugin_lifecycle_test.dart`; plugin visibility/settings race fixtures |
| Distinct disabled, missing-configuration, disconnected and healthy states; bounded/stale health results | `test/plugins/registry/plugin_health_test.dart` |
| No Flutter screens in manifests/runtime; provider-owned factories and static composition | `test/plugins/registry/plugin_architecture_test.dart` |
| EventSub keepalive/reconnect/subscription order, parsing and private whisper isolation; YouTube polling/cursor/late-response behavior | `test/plugins/twitch/event_worker_test.dart`, `test/plugins/youtube/live_chat_worker_test.dart` |
| Disconnect during settings/socket/discovery work, independent platforms, concurrent selection and fresh credentials | `test/plugins/runtime/provider_runtime_lifecycle_test.dart`; existing unified-chat active-worker precedence fixture |
| Immutable/redacted envelopes, private/public isolation, bounded paused queues, atomic publication and explicit overload/restart | `test/services/plugin_event_hub_test.dart`; Twitch/YouTube worker overload fixtures |
| HTTP body/deadline bounds, non-retried writes, physical HTTP/TCP/UDP cancellation, borrowed client ownership and token-write completion | `test/plugins/runtime/provider_operation_policy_test.dart`; Kasa oversized-header fixture |
| Audio/TTS ownership, anonymous playback abort, awaited cleanup, late-start rejection and action cancellation | `test/plugins/sound/sound_lifecycle_test.dart`, `test/runtime/cancellation_test.dart`; no audible output |
| Shared OBS transport shutdown and late connection guards; active-stream automation toggle policy with retained BLE transport | OBS router fixtures and `integration_test/plugins/provider_lifecycle_test.dart`, `heart_rate_lifecycle_test.dart` |

Simulated providers, loopback HTTP/TCP/UDP and injected BLE/audio services establish
lifecycle behavior, not live Twitch/YouTube privileges, OBS/CEF delivery, hardware
compatibility or audio quality.

## Graph invocation, queue and trace contracts

Authoring documents are immutable, and the compiled VM is the production engine with the separate interpreter as its oracle. The dispatch inventory and queue/direct policies live in [architecture](architecture.md#authoring-and-execution).

| Behavior | Executable proof |
| --- | --- |
| Typed direct results versus accepted queue receipts, immutable inputs, original errors and preflight validation | `test/runtime/automation_invocation_service_test.dart`; editor/profile/plan/command/quick-action fixtures |
| Reserved drain ownership, concurrent waiters, exact snapshot/replay and recovery after load failure | `test/runtime/automation_queue_manager_test.dart` |
| Timeout cancellation with awaited physical cleanup, no following-action overlap, owned gap timers and shutdown | Queue manager and `test/runtime/action_queue_test.dart` |
| Session-owned subscriptions/direct work, concurrent activation/replacement, awaited close and retained background failure | `test/runtime/profile_lifecycle_test.dart`, `profile_runtime_test.dart` |
| Plan transition cancellation, rejected waiting navigation, failed activation state, reverse cleanup and preserved cleanup failures | `test/plugins/stream_plans/stream_plan_lifecycle_test.dart`, existing plan manifest fixtures |
| Bounded nodes/edges/events/invocation counters, truncation, paused observers and frame-coalesced visuals without dirty authoring | `test/runtime/execution_trace_test.dart`, `test/graph/execution_visual_adapter_test.dart`, `integration_test/visual/editor_workflows_test.dart` |
| Credentials/private/viewer values omitted by default; safe opt-in fields cannot bypass deny rules; raw error text/stacks omitted | `test/runtime/execution_trace_test.dart` |
| Deterministic compiler symbols, operand validation before actions, invalid documents/contracts, guarded cycles and independent execution parity | `test/graph/compiler_helpers_test.dart`, `compiled_interpreter_differential_test.dart`, existing execution/edge suites |
| Semantic cache invalidation, presentation reuse, bounded identity memo/LRU, exact entry choices and fresh contexts | `test/graph/graph_program_cache_test.dart`, existing execution parity fixtures |

These fixtures use synthetic providers, injected capabilities and loopback services. They do not prove live provider permissions or external side-effect rollback. Timeout/close can still wait for a non-cooperative plugin to finish its owned cleanup. Accepted queue work remains queue-owned when a profile session stops.

## Persistence, resource editors and secrets

The storage catalog covers all canonical resource families plus automations, profiles,
queues, viewer data, plugin settings and chat state. There is no migration decoder or
automatic repair/reset of unsupported files.

| Storage/editor contract | Executable evidence |
| --- | --- |
| Coherent public/state/secret recovery; failed deletes/cleanup; conflicting external bytes preserved | `test/persistence/file_transaction_test.dart`, `resource_recovery_test.dart`, `plugin_settings_store_test.dart`; faults before/after each publication, ciphertext-only secret journal payloads and independent process crash/lock fixtures |
| Strict current formats, optimistic editor revisions, immutable accepted inputs and anchored project factories | `authoring_store_contract_test.dart`, `resource_revision_test.dart`, `project_storage_test.dart`, `test/app/document_session_coordinator_test.dart` |
| Semantic resource fidelity | `resource_codec_contract_test.dart`: all 20 families in both JSON and YAML, unknown fields/state retained, malformed complex collections rejected without rewriting source, unbounded queue timeout and Stream Plan segment fields retained |
| Provider-qualified viewer semantics across adapters | `viewer_store_contract_test.dart`: SQLite/in-memory defaults, scoping, groups, import, pagination, concurrent increments and stale definition edits |
| SQLite migration, backup and process recovery | `sqlite_viewer_data_test.dart`: all-or-nothing file import, source preservation, typed ordering/index use, online backup, archive validation and independent-process commit/crash proofs; [benchmarks and contract](viewer-data.md) |
| Native DPAPI and unavailable secrets | `secret_settings_store_test.dart`, `persistence_safety_test.dart`: real Windows encrypt/decrypt plus deterministic bad-cipher/read/write probes; declared fields merge, unrecognized encrypted fields remain opaque |
| Windows containment and YAML safety | `persistence_safety_test.dart`, `project_storage_test.dart`: traversal, directory collisions, trailing separators, junction/dangling link containment, recursive aliases and non-string YAML keys |
| Catalog ownership and diagnostics | `test/app/project_panel_controller_test.dart`, `test/services/project_catalog_service_test.dart`, `test/plugins/resources/resource_workspace_diagnostics_test.dart`: cached queries, scoped invalidation, shutdown drains and payload-free failures alongside healthy entries |
| Draft/history retention and editor availability | `resource_editor_contribution_test.dart`, resource/overlay editor suites: disabled/unknown/malformed fallback, save failures retain drafts, disable/re-enable preserves mounted editor state; coordinator rejects unavailable-owner save/delete |
| Runtime state versus authoring | `test/plugins/variables/variable_runtime_test.dart`: ID/alias increments serialize; runtime patches preserve newer config and unrelated state, respect disabled persistence and do not recreate deleted resources |
| Native CRUD and restart | `integration_test/resources/resource_crud_test.dart`, `extended_editors_test.dart`, `resource_workspace_lifecycle_test.dart` and overlay fixtures; malformed resource remains visible beside healthy data across app restart without rewriting or showing parser source |

Fault injection proves recovery at controlled journal/member boundaries, including
an abrupt process exit; it is not hardware power-loss certification. Containment
uses pathname checks rather than kernel no-follow handles, so hostile ancestor
replacement during a syscall remains a documented limit. Repository readers
recover coherent generations; raw filesystem readers do not get a simultaneous
multi-file snapshot. Existing bounded external HTTP/protocol paths remain in
force; authorized local authoring files receive no arbitrary new size cap.
Live credentials, provider permissions, external side-effect rollback and production
OBS resources are outside these isolated proofs.

## Flutter UI layout and editor ownership

Coverage includes overlay authoring, responsive layout, structured inputs,
automation/shader controls, provider/status views, resource/profile forms, settings,
variables, chat/commands and remote/support ownership. Tests use borrowed fake services,
isolated storage and loopback transports; they are not live account/device proofs.

| Contract | Evidence |
| --- | --- |
| Immutable snapshots, stable selection, equivalent commands stay clean, one undo step per gesture, unknown fields/state and ID-less shipped layers preserved | Eight `overlay_editor_controller_test.dart` fixtures |
| Resource switching, stale save completion, retained failed-save draft and keyboard undo/redo/save | Four `overlay_editor_lifecycle_test.dart` fixtures |
| Save/canvas reachability, panel/field retention and display scaling | Nine `overlay_editor_layout_test.dart` fixtures at 1024x640, 1280x720, 1440x900 and 1920x1080, each at DPR 1 and 1.5; Ctrl+I hide/reopen and resize retain the mounted editable state and saved content |
| Native compact layout and shortcuts | Additional `integration_test/visual/overlay_alignment_test.dart` scenario uses an actual 1024x640 Windows window, a 300-pixel app-sidebar allowance and Ctrl+I/Ctrl+S to save a retained inspector draft |

Presence updates rebuild only the scoped observer, never the canvas; Flutter's test-only
`debugOnRebuildDirtyWidget` hook verifies this and is restored at teardown. Controller
fixtures cover delayed reader startup/replies, one pending poll, synchronous
failures/retry, close drains and foreign identities.

OBS fixtures use only injected recording actions. They reject writes after a resource
switch and cover captured dimensions/ports, A-to-B-to-A replies, replaced-service errors,
stale dialogs, duplicate writes, pre-write inspection and borrowed-service shutdown.
Ordinary rebuilds issue no OBS reads and no user OBS profile or scene is changed.

Preview and style fixtures cover cross-document dialog notifications, nested
configuration, delayed inspector callbacks with shared layer IDs, external restores of
an edited field, partial signed decimal text and removed stroke/shadow effects.

Graph workspace fixtures cover stale picker results, compact inspector replacement,
concurrent subgraph parameter changes, old run completion, trace rebuild isolation, and
four desktop sizes at DPR 1/1.5 with 150% text and long subgraph names. Schema fields
verify payload-free retry and reject late options from a replaced loader.

Shader fixtures cover retained palette search, reset picker admission and Ctrl+F without
invalidating compiled output. Variable updates cause no catalog reads; Twitch messages
and dashboard refreshes leave unrelated workspaces unbuilt. Plugin and preferences forms
cover declared-settings-only reads, strict numeric parsing, secret redaction and delayed
load replacement.

Dialogs left open across a project, profile or command-manager replacement write to
neither owner. Chat and profile layouts are checked at four desktop sizes, DPR 1/1.5 and
150% text with their actions hit-testable. Remote discovery keeps a newer success over an
older failure; support diagnostics read plugin health only on explicit refresh.

Inspector/canvas fixtures request the reviewed 1440x900/DPR-1 viewport explicitly.
Splitter position and toolbar input state remain mounted across size classes.
Standard/wide layout keeps the 352-pixel inspector; compact layout overlays the panel and
scrolls a height-limited toolbar. It is not a docking system or a saved layout format.

Native Save All assertions wait for the requested document to become the active
editor before modifying it, verify that menu commands are enabled and dismissed,
and await the application's owned document writes through `flushTestApp`
until both tabs are clean before checking persisted graphs.
A frame-count loop is not a disk completion signal on hosted Windows runners.
An injected writer probe blocks each sequential save independently and verifies
that `flush()` remains pending until both complete, with both undo histories intact.

## Local checks and CI

```powershell
./scripts/ci-check.ps1
./scripts/ci-check.ps1 -Integration -Visual
```

The default runs documentation/version checks, overlay tests/typechecking, browser
boundary verification, generated-registry checks, Flutter formatting/analysis/tests,
and contract/product inventories. Integration adds the native Windows lifecycle
suite; Visual captures isolated 1440x900 fixtures and runs catalog/regression checks.
Together, Integration and Visual capture during the same native run. The grouped
native entrypoint compiles once for all 22 fixture files; the fixture-inventory
test prevents new native scenarios being omitted. Individual files can still be
run directly, and the standalone capture command uses a smaller grouped entrypoint.
CI also builds Windows Debug/Release, tests signing helpers with isolated fixtures,
runs startup smokes, and exercises the production overlay in Chromium.

GitHub splits the Windows work across parallel runners:

- flutter-verify runs the unit-test files in three shards
  (`ci-check.ps1 -Stage Flutter -TestShard 1 -TestShards 3`); shard 1 also checks
  formatting and analysis. Each shard uploads its raw
  `.tmp/ci/flutter-tests.jsonl` report, including after test failures.
- windows-build builds Debug and Release separately. Debug also runs contract parity
  and Chromium; Release runs the signing-helper and updater proofs.
- windows-integration runs the `workflows` and `visual` halves of the native suite
  (`test-flutter-integration.ps1 -Suite visual`); `visual` compares the captures.

Without these arguments the local commands run everything.
The required test-windows check is an aggregate that runs even after a dependency
failure and accepts only success from all three jobs. The other required names remain scripts-ubuntu and
release-dry-run. No fixture, assertion, screenshot region or tolerance is dropped.
Native persistence fixtures wait for the editor saved state before reading disk:
fixed animation pumps cannot establish completion of sequential Save All writes.
Command dispatch fixtures await manager notifications after counter persistence
rather than assuming disk writes complete within a fixed sleep.

The release preview is read-only and does not require publishing credentials.
Manual Release reuses successful main-push CI only for the exact planned commit
with every gate completed successfully; otherwise it runs the reusable workflow.
Nightly adds repeated benchmark sampling. PRs target main,
and CI push checks run only on main to avoid duplicate migration-branch runs.

## Focused checks

```powershell
node .yarn/releases/yarn-4.1.0.cjs overlay:test
node .yarn/releases/yarn-4.1.0.cjs overlay:typecheck
node .yarn/releases/yarn-4.1.0.cjs overlay:build
node .yarn/releases/yarn-4.1.0.cjs overlay:browser-smoke
Push-Location packages/showrunner-flutter
flutter test
flutter analyze --fatal-infos
Pop-Location
```

The graph runtime has an interpreter oracle and compiled VM fixtures. Native tests
cover authoring, strict persistence, save/reopen, selection/focus, undo/clipboard,
profiles, queues, resources, remote/provider lifecycle and overlay/shader workflows.
The first-run shell test uses a 1024x640 viewport and scrolls provider controls
into view before asserting hit-testability and clicking. Keep this smaller-screen
coverage so hosted runners exercise the same scrollable setup as desktop users.

Browser smokes launch an isolated Chromium profile and require a responsive CDP
version endpoint within the existing ten-second startup deadline. They accept
the debugging address announced on stderr as well as `DevToolsActivePort`, retain
bounded startup diagnostics and try the next installed Chrome/Edge binary only
when startup fails. `SHOWRUNNER_CHROMIUM_BINARY` selects one explicit executable.
DOM/WebGL/chat assertions run once after readiness; a failed assertion is never
retried on another browser. Launcher fixtures cover missing port files, early
exit, spawn errors, unresponsive endpoints and isolated-profile cleanup.

## Visual checks

Chat/Commands uses the native `application/chat_workspaces_test.dart` fixture:
create/edit/enable/delete, alias-to-queue execution, counters, shared provider history,
filters and reply selection. Review captures go to
`packages/showrunner-flutter/.tmp/chat-ui/`. The catalog fixture scrolls workspace and
group labels into view before selecting them, including lazy rows above a previously
scrolled Tools section.

Advanced command fixtures additionally cover Allow/Deny users/roles/groups,
fail-closed group lookup, named regex captures and a pathological expression that
times out while the UI heartbeat keeps running. Graph plugin fixtures exercise
filtered lifecycle triggers, enable/delete and independent counter/cooldown resets.
Twitch delete/clear events are tested with channel scoping, and whisper input is
asserted absent from public history. Live whisper scopes and privileges remain
unverified.

Preferences fixtures verify strict version/limit validation, platform-scoped
ignore/highlight identities, bounded regex rules, hide-only versus command-block
behavior, authenticated dock updates and preservation of unsupported preferences.
The native fixture edits display/highlight settings; Chromium verifies font and
history-direction synchronization.

Configured chat-action fixtures cover immutable definitions, scoped targets,
platform enforcement, expired/deleted targets and curated public event fields.
The service composition fixture runs a user shortcut through the real saved-graph
queue and verifies resolved viewer/message/argument values. The native fixture
creates and executes a global shortcut and displays a public follow event;
Chromium verifies global/message/event requests and escaped event text.

Rich-emote fixtures cover provider parsing, channel/platform scope, Twitch
fragments with punctuation, trusted HTTPS hosts, animation/static selection,
public-catalog caching and partial provider failure. The widget proof verifies
image semantics and disabled-animation text fallback. Chromium intercepts CDN
requests with a generated PNG and an empty 404, verifying actual image decoding,
failed-image fallback and rejection of a malicious image URL without live CDN I/O.

The Chromium overlay smoke proof also exercises the chat dock with isolated mock
HTTP APIs: two-provider history, text escaping, filters, routing, emoji and reply.
The browser and default fixtures make no live provider calls and do not verify
OBS/CEF itself. The separate public-emote opt-in checks current 7TV/BTTV/FFZ
global responses without OAuth, channel access or writes.

See [the visual harness](../tools/visual_parity/README.md). The historical Electron
catalog is diagnostic; a green comparison does not establish pixel equivalence.
Selected Flutter baselines have explicit regions and a 0.5% differing-pixel limit
at channel threshold 3. Keep the threshold and frozen reference images intact.

### Reviewed inspector baselines

Captures use the supported Flutter/Dart SDK on Windows at 1440x900, DPR 1. The reviewed
regions are label `(1088,168,352,345)` and font `(780,298,660,430)`. They were last
updated when direct sidebar navigation removed the 42 px workspace tab bar: with the
regions aligned, the captures differed by 1.93% (label) and 0.24% (font) because
segmented buttons gained theme borders and the widget list starts lower. No inspector
field changed, and two consecutive runs had zero differing pixels. The per-session
overlay URL below the regions is masked in the committed images.

### Unified chat overlay proof

`test/plugins/overlays/chat_projection_test.dart` checks field/platform/count/
expiry projection and real loopback HTTP capability enforcement, including source
revocation while a read is pending. The real application-composition fixture
connects Chat to that loopback HTTP source and verifies clear propagation.
Runtime fixtures exclude deleted/private/
internal messages and use the same filtered public history as desktop chat.
`unified-chat-source.test.ts` verifies snapshot deletion/clear behavior, outage
expiry, strict bounds and physical cancellation with no late updates or timers.
The Chromium smoke renders real Chat Feed widgets, checks text/HTML safety,
deletes and expires messages, stops polling on source changes and preserves
manual automation history across styling updates. Native authoring and application
composition are covered by the full integration/visual gate.

### Public chat profile proof

`test/plugins/twitch/chat_profiles_test.dart` checks curated public fields, bounded
batches, Shared Chat badge references, CDN restrictions and shutdown rejection.
The chat runtime tests verify that display badges never elevate command roles and
that private email/token fields cannot enter dock snapshots. The native/widget
profile dialog checks loading, fallback and lifecycle; the Chromium modal also
decodes actual avatar/badge image fixtures. The default source performs no network reads until a
profile is opened or recent profiles are requested. Live provider authorization remains
a separate proof.

### Twitch lifecycle and unified chat delivery

Twitch nodes use isolated request fixtures in
`test/plugins/twitch/lifecycle_actions_test.dart` and `channel_tools_test.dart`:
explicit transition IDs/statuses, paging, repeated query IDs, actor defaults,
input rejection, warning/AutoMod payloads, tags, clips and Guest Star sessions.
`chat_account_router_test.dart` verifies separate bot/channel grants, prevents
caller-supplied sender IDs from changing the actor and rejects unavailable bots.
The real loopback HTTP fixture checks repeated query encoding without live calls.

`test/features/chat/chat_delivery_view_test.dart` proves partial-send draft
retention and failed-target-only retry through the desktop composer. Runtime and
dock HTTP fixtures cover validation before writes and safe per-platform results.
`tools/overlay_registry/browser-smoke.mjs` exercises the real Chromium dock,
bot selection, partial delivery, retry and a 360px-wide composer. Source payloads
and credentials remain excluded from dock projections.

These fixtures do not certify live moderation permissions or Twitch eligibility.

## Browser shaders and audio

Export fixtures from the Flutter shader tests with SHOWRUNNER_EXPORT_SHADER_FIXTURES=1,
then run `node tools/overlay_registry/shader-catalog-smoke.mjs` after overlay:build.
The browser test compiles and renders real WebGL output; it does not cover every GPU.
Local native audio tests are opt-in with SHOWRUNNER_LOCAL_AUDIO=1 and can use system
output. Simulated services and successful WAV generation are not subjective audio
quality validation.

## Benchmarks

Nightly runs tool/graph_benchmark_test.dart, tool/graph_execution_benchmark_test.dart
and tool/runtime_benchmark_test.dart five times and summarizes median/p95 values with tools/benchmarks/summarize.mjs.
They verify history/serialization, compiler caching, loops and subgraphs as well as
timings. JIT wall-clock results are not GPU frame rates. Large immutable edits can
exceed one frame; do not claim 60 FPS from these measurements.

### Hot paths

`tool/runtime_benchmark_test.dart` measures what happens while a stream is live:
state changes with many profiles, triggers, queued snapshots, traces of a long run,
overlay state broadcasts, chat rows, dock polling, resource catalogs and variable
actions. Each scenario takes 24 samples after three warmups. Nightly runs it five
times. `tools/benchmarks/chat-dock.mjs` loads the built dock in Chromium against a
fixture chat of 500 messages and reports the renderer time of ten polls.

```powershell
Push-Location packages/showrunner-flutter; flutter test --no-pub --concurrency=1 tool/runtime_benchmark_test.dart; Pop-Location
yarn overlay:build; node tools/benchmarks/chat-dock.mjs
```

Reference comparison on one Windows machine (JIT, the same script on both sides,
nothing else running), before/after the hot-path changes:

| Scenario | Before p50/p95 (microseconds) | After p50/p95 (microseconds) |
| --- | --- | --- |
| State change, 20 idle profiles | 8,813 / 9,634 | 377 / 498 |
| Trigger event, 30-node automation | 3,225 / 3,535 | 3,345 / 3,654 |
| Any State Changed, 10 triggers | 26,732 / 31,479 | 23,403 / 26,441 |
| Queued invocation, 100 list variables | 3,001 / 7,589 | 2,254 / 2,940 |
| 100-node run, another graph open | 88,805 / 93,663 | 3,632 / 8,208 |
| 100-node run, same graph open | 97,948 / 110,633 | 9,529 / 11,136 |
| Unrelated state change, 4 overlays with 16 states | 412 / 522 | 19 / 40 |
| 20 visible chat rows, 3,000 emotes | 4,198 / 4,953 | 158 / 231 |
| Dock poll after a new message, 500 messages | 160,080 / 166,478 | 24,897 / 30,140 |
| Dock poll, quiet chat | 148,233 / 157,039 | 778 / 857 |
| List 50 resources | 151,954 / 168,470 | 55,763 / 61,194 |
| Add to Variable, 50 variables | 169,365 / 178,025 | 3,806 / 4,172 |

The queue history of 20 runs retained 24,840 collections before and 1,261 after;
this counts distinct maps and lists, not bytes. 100 cancelled one-hour waits left
100 timers before and none after. In Chromium a poll with one new message took
140.4 ms of renderer time before and 15.3 ms after, and a quiet poll 5.5 ms and
0.4 ms. The trigger event scenario did not improve, and differences below about a
fifth are within the variation between runs.

### Graph runtime measurement contract

`tool/graph_execution_benchmark_test.dart` records 21 samples after three warmups for linear 100/500/1,000-node, 100-iteration loop and eight-subgraph fixtures. It separates canonical signature construction, cold compilation including its signature, hot cache lookup, VM execution and VM execution with bounded tracing. Reports include program instruction/action/slot/subgraph/wire counts, executed instructions, signature bytes and cache counters. These structural counts are not retained program byte sizes. The authoring benchmark remains a separate gate.

Run from `packages/showrunner-flutter` with Flutter 3.47.7 / Dart 3.13.5:

```powershell
$env:SHOWRUNNER_BENCH_ALLOCATIONS='1'
flutter test --no-pub --enable-vmservice --concurrency=1 tool/graph_execution_benchmark_test.dart
Remove-Item Env:SHOWRUNNER_BENCH_ALLOCATIONS
```

Allocation probes explicitly trace map/list/string classes only during separate untimed operations, then count allocation samples in that operation's VM timeline interval. They are sampled events within a finite VM buffer, not exact total allocations, allocated bytes or retained heap. Large operations can exceed the sample buffer; compare small fixtures and timing distributions without claiming precise memory savings. The probe fails visibly if explicitly requested without a working VM service. The debug service URL is never included in benchmark reports. RPC setup and tracing are outside timed samples. The VM allocation-profile accumulated fields matched current live heap in this environment and produced inconsistent churn deltas; those exploratory values were discarded.

Reference comparison on one Windows machine (JIT, 21 samples), before/after bounded identity memoization:

| Fixture | Hot lookup before p50/p95 (microseconds) | After p50/p95 (microseconds) |
| --- | --- | --- |
| Linear 100 | 364 / 724 | 7 / 21 |
| Linear 500 | 1,914 / 2,895 | 11 / 15 |
| Linear 1,000 | 4,231 / 5,659 | 14 / 23 |
| Loop 100 | 32 / 52 | 5 / 7 |
| Subgraphs 8 | 84 / 262 | 4 / 7 |

For the 100-node fixture, the selected allocation sample count for one hot lookup fell from 4,885 to 1. The improvement applies to repeated lookup of the same immutable document and entry choice; a new document instance must still build the full signature. VM timings varied between runs and do not establish an execution-speed improvement. No frame-rate or end-to-end latency guarantee follows from this microbenchmark. Raw before/after reports remain ignored under `.tmp/graph-runtime`; reproducible fixtures and this measurement contract are maintained here.

The independent interpreter differential suite adds 30 bounded synthetic seeds, each with completion, cancellation and failure modes. It covers wired variables, branches/switches, for/foreach/while loops, nested subgraph calls/returns, per-action observations and final results. Failures include the seed and synthetic serialized graph; fixtures contain no credentials. Tests also assert that execution leaves the authoring document unchanged.

## External services and release proof

Use [live-services.md](testing/live-services.md) and [live-nodes.md](testing/live-nodes.md)
for credentials, eligibility and previously demonstrated limits. Explicitly distinguish
fixtures, API acceptance and delivered real events. Never auto-enable write scenarios
or print tokens. The [release checklist](release-checklist.md) remains an
operator gate. Public packages and the manual Windows release proof are unsigned;
packaging still exercises installed upgrade/rollback without a signature requirement.
The separate signing-helper fixture uses a temporary test certificate only.

## Kick chat verification

Kick uses isolated signed-webhook and HTTP fixtures; no live Kick credentials,
public tunnel or production moderation writes are part of these checks. The
provider fixtures generate RSA test keys in memory, route OAuth/API requests to
loopback, verify PKCE/exact callback URLs and exercise refresh ownership,
cancellation, rotation, replay, bounded admission and subscription cleanup.
Chat tests cover three-platform sends, failed-target retries, Kick command
permissions/counters, profiles, moderation and provider-qualified viewer storage.
The command fixture verifies that Kick events never fire Twitch chat triggers.

Widget checks select all three destinations at 1024x640 through 1920x1080, DPR 1/1.5
and 150% text. Browser smoke checks cover Kick overlay color/history and a
three-platform send that retries only its failed destinations.

Live validation still requires the setup described in
[Chat and commands](chat-and-commands.md#kick-connection-and-live-validation).
A listening local endpoint does not prove that Kick can reach its public URL.
