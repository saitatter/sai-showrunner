# Changelog

## Unreleased

### Features
- Make Home customizable: `Customize` turns it into a 12-column grid where widgets are dragged by their header and resized by their edges or corner, with a ghost that shows the final arrangement before the drop; content adapts to the size of its widget. Widgets can also be moved, resized, removed and added back from buttons, including new optional `YouTube` and `Shortcuts` widgets; the arrangement is saved and `Reset` restores the default.
- Redesign the automation graph editor: `Add node` opens a searchable, keyboard-driven menu at the cursor that lists built-in nodes (logic, math, text, lists, conversion, variables, time, queues) apart from plugins; nodes show their icon, typed ports and compact fields; the toolbar gains zoom, arrange and connection-style controls next to a graph status line, which also warns about nodes that wait for their own result; and the inspector is organized into collapsible cards for details, settings, graph health, subgraphs and the steps of the last run in the order they ran.
- Add node groups to the automation graph: `Ctrl+G`, the toolbar or the canvas menu wraps nodes in a named, coloured area that moves with its contents; drag nodes in or out to change what it holds.
- Give the shader graph the same editor as automations: node cards with icons and typed ports, node groups, the searchable `Add node` menu, arrange, zoom and connection controls, the canvas menu and the card-based inspector. Each shader category has its own icon and colour, and the shader output is chosen by name.
- Snap dragged connections to the nearest compatible port, preferring the same type, and highlight every port that accepts the connection; a refused connection says why.
- Offer each math, text and list operation as its own graph node showing only the inputs it uses.
- Group `New Automation` templates by integration, with a category list, integration icons and a name that follows the chosen template.
- Redesign the Chat Command editor dialog into a compact 2-column desktop layout (core fields + tabbed `Options`/`Cooldowns`/`Sources` on the left, `Permissions` with dual-list `Available`/`Allowed` role rules and `Users & Groups` on the right) to eliminate long vertical scrolling.
- Redesign `Settings` into a flat 2-column desktop layout with a left category/plugin navigation rail (one entry per plugin with settings) and a divider-separated detail pane instead of stacked cards.
- Auto-refresh Home dashboard widgets (OBS connections, Twitch channel status, Stream Plans and Action Queues) when returning to the Home tab or when project resources change.
- Add a full Windows system-tray right-click menu (`Show ShowRunner`, `Hide to Tray`, quick navigation to `Chat`, `Automations`, `Profiles`, `Integrations`, `Diagnostics`, `Open Logs Folder`, and `Quit ShowRunner`) rendered as a borderless dark-themed popup matching ShowRunner's design tokens, anchored cleanly above the taskbar tray icon with keyboard navigation and `tray_manager` fallback.
- Simplify top-level navigation to direct Streamer.bot-style sidebar switching by removing the redundant top workspace tab bar and removing duplicate `Automation Editor` and `Setup` entries from the `Tools` sidebar group.
- Add `Settings > Backup & sharing`: complete project backups (including connections, groups, viewer data, quotes, variable values and counters) restored safely on the next start with replaced files kept, plus export and import of automations whose commands stay disabled until reviewed.

### Fixes
- Name triggers after what happened and actions after what they do (for example Twitch `Chat Message Received` and `Send Chat Message`), replace the internal ids shown for most Twitch triggers, and offer actions that existed twice only once. Existing automations keep working.
- Make six Twitch triggers that never ran work: `Raid Started`, `Raid Canceled`, `Raid About to Start` (with a chosen number of seconds), `Viewer Walk-On`, `Watch Streak Shared` and `First-Time Chat Message Received`. Sign in to the Twitch channel account again to allow the raid and first-time chat ones.
- Give the Twitch raid and shoutout triggers the name and ID of the other channel, which were always empty.
- Show the automation's name instead of its file name when saving, running and in tabs.
- Make notifications opaque and move them to the bottom centre, where they no longer cover the graph toolbar.
- Search a graph by node name, integration or setting value, without internal ids in the results, and list past runs by result and time.
- Limit the close highlight of automation tabs to the button itself.
- Restyle switches with the app's violet accent and a constant-size thumb.
- Use a compact switch in the integrations list, and organize the left sidebar into labelled sections with clearer selection, hover and expand states.
- Make the node menu's filters list the matching nodes, and hide nodes that belong to disabled integrations.
- Give math, text, list, random, time and variable actions output ports, so their results can be connected in the graph; values without a fixed type, such as variables, now connect to any basic input.
- Replace drop-downs and popup menus with compact ones that have no blank space above or below their entries and shorten entries wider than their panel.
- Flatten Material `Card` elevation/margins across the desktop theme into hairline-bordered studio panes, give dashboard panels an integrated header strip, and use flat divider-separated rows on `About` for a cleaner, less card-heavy desktop look.
- Show pointer hand cursors on interactive buttons, add a distinct red hover highlight on Twitch tag delete icons, simplify the top system bar by removing `Edit` and `View` dropdowns, and redesign the `About` workspace.
- Make button hover/pressed states clearly distinct across primary, secondary and icon buttons, and route Home's `Setup OBS` and OBS card actions directly to the dedicated `Integrations → OBS` workspace instead of the raw `Resources` page.
- Refine global desktop styling in `ThemeData`: replace large 28px dialog/card corners with crisp 6–8px studio corners, tone down primary filled buttons to a cohesive muted violet with white text, and give secondary/Cancel buttons a subtle dark surface fill and border.
- Disable Material ink-splash ripple fill animations on desktop buttons, tabs and interactive surfaces (`NoSplash.splashFactory`) while preserving hover and focus feedback.
- Register the `edit.delete` command in `AppCommandRegistrar` so opening the top `Edit` menu no longer throws `Command is not registered: edit.delete`.
- Allow cancelling pending Twitch and YouTube browser OAuth sign-ins directly from First-run setup (and release loopback callback servers immediately on cancel, Back, Skip or dialog close) instead of waiting for the 5-minute timeout when the browser tab is closed.
- Improve First-run setup wizard visual contrast with distinct dark-slate surface layers, clearly visible step progress track and labels (`Twitch`, `YouTube`, `OBS Studio`, `Done`), bordered account cards and styled status callouts.
- Use ShowRunner's own public Twitch OAuth Client ID registered for `http://localhost:17563/oauth/callback` instead of the legacy upstream CastMate Client ID, fixing `redirect_mismatch` errors during Twitch Channel and Bot sign-in, including when an earlier version saved the old ID in the settings.
- Release `timer`, `repeat` and `cron` triggers immediately when a profile stops, so they no longer block profile changes or closing ShowRunner, and react to timer changes without polling variables.
- Accept Sunday as `7` in cron weekday ranges such as `5-7`, and run on either day field when both day-of-month and day-of-week are restricted, as standard cron does.
- Keep variable updates made while definitions reload instead of replacing them with older stored values.
- Keep ShowRunner running when one integration cannot start (for example an occupied HTTP port or an offline DonorDrive campaign); the failure is announced and listed in Diagnostics.
- Keep retrying Twitch EventSub with capped backoff during longer outages and at startup without a connection, and allow for keepalive delivery jitter.
- Stop replaying YouTube chat history as new messages after connecting, follow the polling interval requested by YouTube and stop polling when the broadcast ends.
- Deliver YouTube deletions (including those made by moderators), bans, milestones and gifted memberships to their own triggers instead of empty chat messages.
- Subscribe to and decode the Kick follow, subscription, gifted subscription and livestream status events behind their existing triggers.
- Bound HTTP Request actions and provider calls with a timeout, response limit and cancellation, and optionally stop an automation when the server reports an error.
- Send HTTP Request text in any language, including emoji and the body of a `GET`, and offer the status code, success, response text and response data as separate outputs. Automations that read the response from `Result` now find it in its `data`.
- Add a PowerShell `Input` field that passes viewer text as data through `$env:SHOWRUNNER_INPUT`, honour its working directory, and refuse shell syntax in launched app arguments.
- Send the correct `$type` field in Bluesky posts.
- Make `File > Exit`, `Install and Restart` and update rollback actually exit instead of hiding to the tray, and cancel the pending update when the restart is cancelled.
- Update portable copies without touching their user data, keep the Windows uninstaller and installed version entry intact, relaunch after a failed update and show why it failed.
- Attribute quotes without an author to the viewer who triggered them.
- Show whole numbers without a decimal point (`5` instead of `5.0`) in templates and in math, random and conversion results, and let `min` and `max` compare every value.
- Treat `{{ }}` in values that arrive through a graph connection, such as chat messages, as plain text, so viewers can no longer read variables through an automation.
- Make `Start or Stop Timer` toggle the right way round and keep the time left when a timer stops.
- Let automations in active profiles read current variables and states instead of the values from when the profile started.
- Keep a profile the way `Activate`, `Deactivate` or `Activate or Deactivate Profile` left it until its own activation condition changes, and let a profile deactivate itself.
- Keep a manually activated profile running when another profile is opened, and open profiles that appeared after the `Profiles` page was loaded.
- Say in the graph editor that triggers only work inside a profile when an automation outside one contains them.
- Keep the app responsive while a stream is live: state changes no longer reread every profile, and queued runs share the values they start with instead of copying them.
- Stop `Any State Changed` and condition triggers from starting themselves again when their automation changes a variable or state, which never ended.
- Stop a profile deleted from the sidebar, which kept running until the next restart, and run its `On Deactivate` automation. Changes made to a profile from the sidebar apply at once.
- Read resource, automation and profile lists faster by loading several files at once.
- Forget the value of a deleted variable, which templates and triggers kept seeing, and change variables without rereading all of them.
- Stop `Timer Elapsed` from firing for timers that ended before the profile started, for example at every app start.
- Free the timers of waits that were cancelled instead of keeping them until they would have ended.
- Run long automations without slowing down an open graph editor.
- Show and complete emotes without searching the whole emote catalog for every chat message.
- Show the role symbols of moderators, VIPs and others in the OBS chat dock, where each was a question mark.
- Make the OBS chat dock lighter: a quiet chat transfers nothing, a new message no longer rebuilds the list, and an open message menu stays open.
- Send overlays and remote dashboards only the states that changed.

### Refactors
- Use the standalone `material_ui` package, because Flutter 3.50 deprecates the bundled Material library.
- Move provider dashboard cards (`ObsConnectionDashboardCard`, `TwitchDashboardCard`, `StreamPlanDashboardCard`) into their respective plugin UI modules (`lib/plugins/<provider>/ui/`) and contribute them through `FlutterPluginRegistry.registerDashboardWidget` so `MainDashboardWorkspace` stays completely plugin-agnostic.
- Remove leftover workspace tab-bar code, rebuild only the last visible workspace at startup, and record tray, shutdown and profile failures in the application log.
- Split the setup page, Twitch contracts and Twitch workspace into focused files.
- Remove the legacy TypeScript schema and Twitch packages and unused overlay helpers, shrinking the OBS overlay script from 425 KB to 127 KB.
- Remove unused Dart barrel files and the unbound queue-history adapter.
- Drop the redundant ShowRunner prefix from Dart file, class and function names.
- Split the Windows CI checks across parallel runners and stop restoring the Pub cache twice; every check still runs.

### Docs
- Rewrite contributor notes for the current project and drop superseded captures and historical test-run logs.

### CI & Build
- Check native packages of pull requests on Linux only; macOS packages are built and verified for each release.
- Refresh the shared-controls golden for the current desktop theme and record the intentional Edit/View menu removal in the product inventory, restoring the required CI gates.
- Fail the parity gate when the committed parity report is stale.
- Align the native Windows integration suite with the current setup, command editor and workspace-closing UI.
- Update the reviewed overlay inspector captures for the layout without a tab bar.
- Update Vite, Vitest and transitive JavaScript build tools to versions without known advisories.

## 2.2.1 - 2026-12-20

### Fixes
- Preserve draft release tag names when formatting release notes so GitHub release publication never loses the target tag.
- Attach the release-banner date sticky note to a CRT monitor memo bracket instead of floating above the desk.

### CI & Build
- Build and smoke-test a Windows x64 Inno Setup installer (`ShowRunner-Flutter-windows-<version>-setup.exe`) alongside the portable ZIP and SHA-256 checksums.

## 2.2.0 - 2026-12-20

### Features
- Add a built-in `quotes` plugin (`addQuote`, `getQuote`, `randomQuote`, `deleteQuote`, `listQuotes`, `quoteAdded`) persisted in SQLite via `ScopedPluginDataStore`.
- Enhance the automation graph node picker with kind filter chips (`All`, `Triggers`, `Actions`, `Flow`) and sorted category grouping headers.
- Add ADR-003 versioned external plugin wire protocol (`ExternalPluginManifest`, `ExternalPluginTransport`) and `ExternalPluginProxyModule` bridging out-of-process actions, triggers, health checks and permission-checked `ScopedPluginDataStore` RPCs.
- Add versioned `AutomationBundleService` (export, conflict preview and atomic import of automations and commands) and checksum-verified `ProjectBackupService` ZIP snapshots excluding OS-bound secrets.
- Expand YouTube with `timeoutUser`, `updateBroadcast`, `transitionBroadcast` actions and `messageDeleted`/`userBanned` triggers, and expand Kick with `updateChannel` plus `channelFollowed`, `channelSubscribed`, `channelGiftedSub` and `livestreamStatusChanged` triggers.
- Add `time:cron` trigger and `time:currentTime` action, pure data actions (`ShowRunner:math`, `ShowRunner:stringOp`, `ShowRunner:listOp`), `overlays:clearAlertQueue` / `overlays:overlayConnected` and `dashboards:updateButton`.
- Expose OBS WebSocket v5 graph triggers (`sceneChanged`, `previewSceneChanged`, `streamStateChanged`, `recordStateChanged`, `replayBufferSaved`, `sourceVisibilityChanged`) and scene/recording actions (`getCurrentScene`, `getSceneList`, `setPreviewScene`, `pauseResumeRecord`), `sound:stopAllSounds`, plus `getViewerVar`, `resetVariable` and `viewerDataChanged` in Variables.
- Add a transactional SQLite `PluginDataStore` (`state/plugin-data.sqlite`) partitioned by plugin ID and namespace so plugins can persist their own structured runtime state and atomic counters through the host context.
- Add Kick chat with broadcaster sign-in, signed webhook reception, unified history and commands, user/app-bot sending, moderation shortcuts and OBS dock/Chat Feed support.
- Add a Unified Chat source for OBS Chat Feed widgets, with platform filters, message limits, expiry, deletion/clear synchronization and overlay-scoped access while retaining automation-driven feeds.
- Show public chat profiles with provider avatars, graphical badges and session message counts in desktop chat and the OBS dock, with bounded on-demand Twitch lookups and safe image fallbacks.
- Add Twitch message-menu shortcuts for pins, warnings and VIP/moderator roles in desktop chat and the OBS dock, with required warning reasons and platform-specific choices.
- Send unified chat messages to Twitch and YouTube together, choose the authenticated Twitch broadcaster or bot, and retry only failed destinations while retaining the draft in both desktop chat and the OBS dock.
- Add dedicated Twitch channel tag reads/replacement, temporary clip download URLs and Guest Star session, invitation and slot actions.
- Complete Twitch poll and prediction lifecycle nodes, chat pin/unpin, VIP/moderator role actions, warnings and AutoMod decisions, with progress and moderation triggers carrying their event details.
- Store Viewer Data in indexed SQLite tables with transactional updates, provider-qualified identities, safe one-time import of existing files, consistent online backups and portable import/export. Keep viewer values out of SQL profiling traces in development builds.
- Add macOS Intel/Apple Silicon installers and portable ZIPs, plus Linux x64 DEB installers and portable archives, with secure OS-keyring credentials, platform data directories and native window/browser lifecycles with awaited window setup and Linux renderer lifetime retained through engine shutdown; preserve stored secrets when OS keys or key metadata are missing, and report Windows-only global input as unavailable without aborting desktop startup.
- Add shader graph node search with Ctrl+F and a snap-to-grid toggle using the shared immutable canvas controls.
- Keep overlay canvas/save actions usable in compact desktop layouts, with a keyboard-toggleable inspector/layers panel that retains draft and focus state across resizing.
- Add semantic overlay edit history with keyboard undo/redo/save, stable layer selection and one undo step per canvas gesture.

### Fixes
- Allow `setViewerVar` and `offsetViewerVar` graph actions to target Twitch, YouTube or Kick via an explicit `provider` field or the active event `platform` instead of hardcoding Twitch.
- Keep shared application services and other providers running when an optional Twitch, YouTube or Kick connection fails, with visible per-provider errors and independent retries.
- Keep Twitch/YouTube requests on current authenticated sessions after sign-in or account replacement, share refreshed credentials with event workers and reject stale refresh writes.
- Bound OAuth token requests, cancel their owned HTTP clients and close clients on failed connections without exposing response bodies.
- Reject invalid YouTube ban durations before sending moderation requests, so malformed timeouts cannot become permanent bans.
- Observe OAuth callback cancellation while the browser is opening and release the loopback listener when authorization request construction fails.
- Extract Windows update archives directly with .NET `ZipFile.ExtractToDirectory` so updates do not fail when launched from environments with PowerShell 7 archive modules on `PSModulePath`.
- Reject malformed Remote/Satellite identities, SDP and ICE before creating native peers or applying candidates; require typed share-list identities instead of coercing payload values into account IDs, project only rendered dashboard fields and bound/sanitize remote state subscriptions.
- Bound shader source, uniform and GPU surface resources, reject non-finite GPU inputs and release renderer resources once while ignoring queued frames after disposal.
- Remount the browser widget renderer when a saved widget changes type while retaining its ID, instead of updating the previous widget implementation with another type's fields.
- Scope audio cancellation by overlay and playback ID, cancel duration timers on abort/shutdown and report undelivered playback as failed instead of successful.
- Require overlay-scoped browser capabilities for config, media and WebSocket access, store the installation secret encrypted, bootstrap HttpOnly path-scoped cookies and restrict state/viewer projections to configured widget fields; existing OBS sources need the current Browser Source URL copied or fixed from the editor.
- Render leaderboard names and selected values in the browser's row format, reuse numeric-aware row ordering across providers and bound provider prefixes and paginated response size.
- Recheck shared-dashboard permissions and current button definitions before remote commands, close revoked sessions on refresh, bound pending remote RPCs and keep provider error text and stale callbacks out of disconnected sessions.
- Prevent stopped, timed-out or unregistered HTTP handlers and endpoint routes from continuing dispatch; serialize listener startup/shutdown so concurrent starts cannot leak a server.
- Ignore obsolete remote discovery failures and connection/RPC continuations after workspace replacement; keep provider, startup, registry and queue errors out of public diagnostic payloads.
- Keep chat moderation and command dialogs on their original runtime/manager, retain newer composer drafts after sends and prevent duplicate submissions or raw provider error displays.
- Keep profile trigger choices, activation and save completion scoped to the selected profile; retain newer edits during saves and keep profile/condition controls usable with enlarged text.
- Keep resource catalogs, open dialogs and Stream Plan actions tied to their original project; reject stale CRUD submissions and show safe retry feedback after failed operations.
- Keep plugin/settings loads and OAuth completion scoped to their form owner; reject malformed numeric settings, retain failed drafts and redact credential-bearing configuration previews and provider error payloads.
- Stop chat messages from rebuilding Twitch controls and triggering health reads; keep dashboard queue counters scoped to each named queue and observe live queue, plan and provider status at the corresponding card.
- Prevent delayed viewer-table queries from replacing newer sorting/project results, and refresh displayed variable values without rebuilding unrelated viewer controls.
- Retain shader palette search across panel toggles, reject picker results from a reset graph and show unsupported shader documents without raw exception payloads.
- Keep graph pickers, diagnostics, compact inspectors, parameter forms and run completion scoped to their document; prevent long subgraph names from overflowing the toolbar and hide provider error payloads in resource fields.
- Refresh edited style inputs after undo or external changes, keep open font editors on current values, and preserve removed/null optional effects instead of restoring them from defaults.
- Isolate open preview dialogs from document switches and preserve additional preview configuration fields during editing and saving.
- Keep OBS source dialogs and delayed responses scoped to the selected overlay/connection, preventing old dialogs from creating sources for a new document.
- Reject delayed overlay presence replies from previously selected documents instead of displaying another resource's connection status.
- Keep overlay inputs and save completion isolated when switching resources, preserve layer selection after deletion, keep open layer menus on their original layer after reordering and show save failures without exception payloads.
- Persist variable values without replacing concurrent authoring edits, unrelated state or deleted resources; serialize ID/alias updates and initialize defaults before reset.
- Preserve unbounded queue timeouts and unknown Stream Plan segment fields across restart/editing; reject malformed nested resource data before overwriting it.
- Preserve unrelated settings during OAuth refresh and save verified YouTube credentials/channel identity together; reject outdated login/account writes.
- Keep the project catalog cached across unrelated UI rebuilds, refresh it through an owned storage watcher and report unreadable directories without discarding healthy project entries.
- Keep unreadable resources visible with safe diagnostics instead of hiding them, and prevent malformed parser source from reaching resource errors/logs.
- Serialize viewer updates across repository owners, reject stale definition edits and report corrupt viewer data instead of silently skipping it; preserve provider-qualified identities and group membership.
- Keep resource form drafts open after failed saves and prevent duplicate submissions without exposing credential-bearing errors.
- Reject stale resource, automation, profile and queue editor saves/deletes and concurrent profile activation updates and duplicate creation instead of silently replacing another owner’s data; preserve newer in-flight edits when advancing the saved baseline.
- Reject dangling filesystem redirects and recursive YAML aliases, handle secret roots with trailing separators and clear native DPAPI buffers after use.
- Recover plugin settings and encrypted credentials together after interrupted saves, reject stale settings forms, serialize independent owners and keep unknown encrypted fields opaque to editors and public settings/resource files; publish dock registration and its token together.
- Recover resource config, runtime state and encrypted credentials as one generation after interrupted saves/deletes; serialize repository owners across processes and preserve externally changed files on recovery conflicts.
- Fail visibly when encrypted credentials are unavailable, reject declared secret writes without encrypted storage, and preserve unsupported or mismatched resource documents instead of overwriting them.

### Refactors
- Remove redundant directory-name prefixes from 99 Dart files under `packages/showrunner-flutter/lib/` and update all imports and surface references.
- Split the OBS overlay widget implementations from `plugins/overlays/overlay/src/widgets.ts` into dedicated modules under `src/widgets/`.
- Store persistent global variable runtime values in transactional SQLite via `PluginDataStore` instead of rewriting resource JSON files on every update, while preserving fallback reads of existing resource state.
- Move shared toast feedback and name dialog widgets into `components/` so overlay editor plugins do not import `app/`, and enforce cycle-free Dart imports in CI.
- Extract OBS workspace transform/input-settings dialogs and Twitch channel-point reward dialog into dedicated UI modules.
- Break the graph runtime projection/value import cycle and split `LogsWorkspace`, `AboutWorkspace` and `UpdateWorkspace` into dedicated files under `features/support/`.
- Store chat command counters in transactional SQLite with one-time JSON import, shared SQLite open options and owned repository teardown instead of rewriting a single JSON file on every command execution.
- Move Twitch, YouTube and Kick event session lifecycles into their respective provider plugins while keeping shared worker supervision in the plugin runtime.
- Separate chat domain models, command runtime, delivery and profile services from Flutter views; keep inbound message parsing and event subscriptions with each provider.
- Keep Flutter UI contributions in a separate owned registry so plugin runtime contracts no longer import widget contracts or form a UI/runtime dependency cycle.
- Separate Remote/Satellite control-session ownership from signaling and WebRTC adapters; start bounded RPC deadlines before native sends, close stale channels and settle timers/writes on teardown without late state updates; serialize signaling startup/stop and release sockets/native peers that arrive after shutdown, bound host sessions/ICE queues and cancel owned file-watch timers, closing native peers before waiting for blocked offer creation.
- Generate shared render budgets for Dart/TypeScript and separate typed shader frame inputs from WebGL calls; preserve semantic-only GLSL invalidation and reject oversized authoring graphs without changing saved documents.
- Give overlay peer admission its own manager, with authenticated connection limits and awaited join/configuration/serving teardown behind the existing service facade.
- Coalesce overlay state snapshots with one in-flight update per connection, skip unchanged values, retain the latest queued values and drain pending state promises on disconnect without coalescing events or widget commands.
- Separate overlay HTTP resources, canonical media containment and audio ownership; project browser configuration from declared widget fields, omit shader authoring documents and bound render resource allocation.
- Separate chat dock listener ownership, immutable HTTP routing and typed command/snapshot contracts; validate payload shapes and platform limits before provider work, return safe error codes and serialize dock restart/shutdown.
- Use generated, versioned resource-scoped envelopes for Remote/Satellite control channels, reject recent request replay and bound active operations; serialize satellite disconnect cleanup and ignore messages after disposal.
- Separate overlay browser RPC dispatch, validate method arguments before repository/event access, cap viewer pages and state subscriptions, and reject widget calls targeting another overlay or a deleted widget.
- Generate one strict, versioned overlay WebSocket envelope for Dart and TypeScript, bind messages to their overlay resource and return payload-free RPC errors; reject unsupported wire formats and bound browser connection/send lifetimes.
- Give overlay WebSocket peers owned request timers, bounded pending/in-flight calls and replay protection; close expired peers, drain pending joins on shutdown, cap connections before loading resources and bound browser-side pending RPCs before allocating timers.
- Separate remote discovery transport from its workspace, cache plugin-health requests in an owned diagnostics panel and provide explicit health refresh without issuing reads during ordinary rendering.
- Separate the virtualized chat timeline and command editor form; isolate live message notifications from workspace filters/search while leaving history, actions, permissions and cooldowns in their existing runtime owners.
- Separate profile trigger selection and inline automation panels, guard asynchronous loading after close and remove an unused session/disposal path while retaining managed runtime ownership.
- Separate resource creation forms from catalog routing and capture repository, registry and runtime owners before asynchronous editor work.
- Separate integration metadata/search/usage from settings drafts and interface preferences, share typed setting fields and load one coherent settings baseline outside rendering without reading plugins that declare no settings.
- Give Twitch chat activity and channel refresh independent view owners, split dashboard cards and share reusable workspace notices without moving provider workers into widgets.
- Separate global variables, viewer queries and value forms; cache the variable catalog, coalesce refreshes and keep per-value notifications away from filesystem reads.
- Separate shader toolbar, palette, inspector, search and compile-result presentation; palette filtering no longer rebuilds the shader workspace or invalidates compiled output.
- Extract automation graph toolbar, node picker, inspector, parameter form and resource-field loading; refresh execution controls and node visuals without rebuilding the authoring workspace on trace updates.
- Split structured overlay inputs into focused font, text/alignment, geometry, outline, background and gradient controls with shared inspector sections, optional groups and schema field rendering.
- Give overlay preview settings an owned form with retained disabled values; reset inspector presentation on document identity changes and reject delayed inspector edits from old documents.
- Separate overlay OBS orchestration from toolbar rendering, with captured operation targets, debounced/coalesced inspection, owned writes and payload-free retry status.
- Own overlay presence polling separately and refresh only status/URL widgets, avoiding canvas rebuilds, overlapping polls and exception-bearing browser errors.
- Move overlay authoring, semantic dirty state, immutable snapshots and save ownership into an independently testable editor controller; give responsive layout, the inspector/layers splitter and layer list/actions separate presentation owners.
- Validate resource configurations through provider-owned codecs shared by storage and editors, with distinct unsupported-schema diagnostics and semantic JSON/YAML round-trip coverage for every resource family.
- Route application and provider storage through typed project factories anchored to the app directory, including public config, journals, locks and encrypted credentials; remove unused untyped resource writers and route project commands, chat/usage catalogs, provider automation loading and profile activation through the same owners.
- Share typed single-document storage across automation/profile/queue repositories, with explicit domain store contracts and validation under the same owner lock as atomic publication.
- Split resource editors into provider-owned Flutter libraries and contribution packs, with separate overlay toolbar/palette/rename controls and dashboard creation forms, shared inputs, explicit editing capabilities and safe read-only fallbacks that block unavailable plugin writes while retaining mounted document drafts/history.
- Catalog persisted document ownership, formats and required public/secret coherence boundaries from canonical resource declarations.

### Docs
- Document Kick Developer setup, isolated webhook forwarding, live-account requirements and native/browser verification limits.
- Document Twitch lifecycle/moderation scopes, multi-send accounts, public profiles, scoped OBS chat setup and their isolated verification limits.
- Document Viewer Data's SQLite ownership, source-preserving migration, backup/interchange commands and measured query costs at 1K, 10K and 100K viewers.
- Align contributor rules, repository ownership and release-note guidance with the shared Collectarr model, including editorial summaries, banner history and parallel CI gates.
- Document desktop package formats, proof hosts and Rosetta coverage limits, OS-keyring behavior, portable data locations, default SDK rendering, confirmed upstream Linux lifetime issues and the criteria for removing the application workaround.
- Document overlay/Remote transport ownership, public projection limits, authentication and measured browser/native/visual proof boundaries.
- Document completed workspace view-state boundaries, editor/dialog ownership, responsive input contracts and measured Flutter/native/visual checks, including active-document identity and owned Save All completion, with explicit live-provider/device limitations.
- Document typed storage ownership, journal recovery and stale-write policy, provider editor/codec boundaries, secret handling and measured Phase 04 validation limits.

### CI & Build
- Prepare release version commits and annotated tags locally instead of pushing from Actions with an expiring `RELEASE_TOKEN` PAT, while keeping `Release` manual on `main` for packaging, smoke proofs, banner generation and publication using `github.token`.
- Include bare-relative and conditional Dart imports in the architecture inventory, with fixtures distinguishing lexical dependencies from runtime-cycle claims.
- Run the required CI and desktop-package checks for pull requests targeting feature branches as well as main, while retaining main-only push checks and manual release publication.
- Await restored overlay editors in native persistence checks so asynchronous startup does not race saved-state assertions.
- Run Flutter analysis/unit tests in parallel with native Windows builds and integration checks, preserve all required gates and upload machine-readable Flutter test results.
- Format release descriptions with a versioned editorial summary, complete commit credits and immutable streaming-studio banners with the official application logo, locally bundled licensed emoji highlights and human-only contributor statistics; maintain historical summaries for every published version and preview or regenerate descriptions through a separate manual workflow.
- Build and smoke-test macOS/Linux installer and portable artifacts in isolated CI, with verified target architectures, macOS x64 execution through Rosetta on Apple Silicon, separate build/verification status and only required native dependencies; publish releases only after every platform package passes, retain application logs and native launcher crash diagnostics, verify unlocked CI keyrings and wait for complete application startup and rasterized frames before running or closing scenarios, and cancel obsolete proof jobs independently per platform.
- Run a real Dart/Chromium authenticated overlay transport smoke in full local checks and Windows CI, alongside DOM/WebGL verification.
- Verify generated overlay and Remote/Satellite protocol codecs alongside widget contracts so runtime wire-schema drift fails CI; derive Dart formatter language from the package SDK constraint so clean checkouts and configured workspaces produce identical output.
- Verify workspace/dialog replacement, scoped chat and health rebuilds, layer-menu identity and desktop size/DPI behavior; await active document identity, accepted resource operations and sequential native Save All writes before checking persisted results.
- Add isolated persistence failure probes for mixed credential/config generations, hidden decryption failures, unsupported envelopes and resource identity confusion; await real filesystem completion in variable UI fixtures and ignore generated fixture owner locks; verify malformed resources survive native application restart without hiding healthy data or exposing parser source.

## 2.1.0 - 2026-10-21

### Features
- Bound trace event/node/edge retention with explicit truncation counters, coalesce paused observer notifications and refresh execution visuals once per frame with stable run selection.
- Add immutable Twitch/YouTube provider events with credential redaction, private/public feed separation and bounded delivery queues that report overload without silently dropping accepted events.
- Render rich chat emotes with Twitch fragments and 7TV/BTTV/FFZ catalogs, bounded caching, animation preferences and text fallback.
- Add configurable global/message/user/event chat automation actions and a public Twitch/YouTube event feed in chat and the dock.
- Add shared chat display preferences, user/text/role highlights and bounded ignore rules with explicit command-blocking controls.
- Add keyboard command and local-action menus, paused chat views and exact user filtering in chat and the OBS dock.
- Add advanced command permissions, bounded regex, private Twitch sources, graph management actions and external Twitch moderation synchronization.
- Add managed Twitch/YouTube chat commands with aliases, argument parsing, permissions, cooldowns, persisted counters and named automation queues.
- Add unified Twitch/YouTube chat with channel-scoped moderation, emote suggestions and an authenticated local OBS browser dock.

### Fixes
- Cancel active Stream Plan graphs at close, reject waiting transitions and clear failed provisional state while attempting all component cleanup and preserving cleanup failures.
- Keep credentials, private chat and sensitive viewer values out of trace previews; capture arbitrary result text only through an explicit trusted contract and retain error codes/types instead of raw exception text.
- Cancel and await profile-owned trigger work at session/host shutdown, prevent duplicate managed activation and retain background failures without unhandled futures.
- Keep timed-out queue actions owned until cleanup finishes, await standalone queue shutdown, cancel gap timers and allow retry after a temporary queue-load failure.
- Make concurrent queue drains share ownership before queue lookup, so waiting callers cannot report completion while an action is still running.
- Release owned audio playback, speech and Windows synthesis processes at module shutdown; propagate action cancellation before routed TTS playback.
- Start every cancellation abort callback before notifying synchronous waiters, preventing cleanup continuations from skipping physical shutdown.
- Prevent delayed Twitch/YouTube chat startup or broadcast discovery from reactivating disconnected sessions; release their owned requests on disconnect.
- Reject oversized TP-Link Kasa TCP frames from their headers instead of continuing to buffer their bodies.
- Stop reporting unconfigured or unverified provider connections as healthy; skip disabled health probes and bound their response deadline.
- Prevent overlapping YouTube chat polls and ignore late responses or errors after stopping the worker.
- Close the shared OBS action connection at host shutdown and prevent delayed requests from reopening it afterward.
- Disable graph run shortcuts when another workspace is active or the application runtime is unavailable.
- Close malformed or oversized overlay WebSocket peers safely and bound pending RPC calls and response deadlines.
- Reject forged HTTP authorities and foreign-origin remote-button requests before exposing data or dispatching actions.
- Preserve settings through temporary Windows file-sharing locks by retrying atomic replacement without removing the original.
- Preserve workspace navigation during startup restoration.
- Enforce configured Twitch chat-trigger filters.

### Refactors
- Memoize full semantic compiler signatures by immutable document identity in a bounded cache, retaining payload equality, entry-point invalidation and fresh runtime contexts; expose cache counters and repeatable timing/allocation probes.
- Isolate compiler labels/slots and pure VM value operations, preserving the 16-opcode format and validating program operand addresses before actions run.
- Separate trace models, events, snapshots, session production and retention behind the existing public trace facade without coupling them to Flutter or saved graphs.
- Separate typed queue source metadata from captured automation snapshots and isolate nested context collections so explicit replay uses the original graph and inputs.
- Route editor runs, inline tests, chat, graph actions, profiles and Stream Plans through typed graph invocations with immutable context snapshots, distinct queue receipts/results and classified failures; cancel inline tests when their editor closes.
- Share bounded provider I/O and retry policies while keeping protocol adapters separate; cancel owned requests at shutdown and finish token persistence already in progress.
- Own canonical resource declarations alongside each provider and derive the shared editor lookup from those same contracts.
- Separate Twitch EventSub sockets, subscription declarations and event parsing, plus YouTube event parsing, from worker lifecycle management while preserving event routing and payloads.
- Track plugin lifecycle separately from automation enable policy; serialize persisted toggles, start previously skipped modules once, preserve unused-registry teardown and roll back failed activation without disconnecting shared chat.
- Move first-party provider setup into owned, statically imported factories and separate Flutter UI assembly from transport composition without changing saved plugin contracts.
- Validate first-party plugin packs atomically, including dependency order, ownership, contract versions and canonical Flutter resource editor coverage before lifecycle startup.
- Compose application startup and workspaces through explicit owners, scoped capabilities and feature-owned registrations; isolate Stream Plan state per application.
- Retain asynchronous runtime and tray teardown, cancel background work, flush variable edits before registry shutdown and release reached plugin modules after partial startup failures.
- Give navigation, document sessions and execution workflows explicit owners with validated navigation persistence and guarded asynchronous saves; native fixtures await flush and shutdown before restart or storage cleanup.

### Docs
- Document graph invocation/queue ownership, profile and plan shutdown, trace privacy/retention, compiler/cache boundaries and measured Phase 03 validation limits.
- Document first-party provider composition, lifecycle/enable semantics, cancellation, bounded event delivery and the corresponding validation boundaries.
- Document application ownership and shutdown contracts, network trust boundaries and remaining baseline security work with measured validation evidence.
- Clarify that corrections made while implementing new features remain in their feature entries rather than release fixes.
- Document chat setup and remaining Streamer.bot differences using static .NET evidence and an isolated runtime UI comparison.

### CI & Build
- Keep the packaged updater smoke independent of release version bumps and run it in the Windows build gate before publication.
- Restore unpublished release notes and preparation metadata so failed draft attempts do not consume public release versions.
- Verify the About screen against the declared package version so release version bumps preserve the UI test contract.
- Run Windows packaging after successful release preparation when exact-commit CI reuse skips fresh validation; keep failed preparation and dry runs blocked.
- Validate corrupted graph contracts, unsupported versions and bounded control cycles; compare compiled and interpreted execution across 30 deterministic graph seeds, including nested calls, branches, three loop types, intermediate action state, cancellation and failures with reproducible synthetic graph dumps.
- Launch browser smokes through a responsive CDP endpoint, retain startup diagnostics and try another installed Chromium browser when startup fails.
- Add a reproducible cross-runtime source/import inventory and baseline behavior contract matrix.
- Wait for asynchronous command dispatch and Save All writes to complete before checking persisted lifecycle results.
- Speed up visual catalog comparisons by avoiding per-pixel allocations while preserving reports, diff images and strict thresholds.
- Scroll lazy sidebar groups into view before opening resources in the native visual catalog fixture.
- Add opt-in public 7TV/BTTV/FFZ catalog contract probes without credentials or account writes.
- Recover draft release assets using the protected publishing job's permissions.
- Pass named packaging parameters correctly when building Windows releases.
- Wait for shader field edits to settle before switching inputs in native workflow tests.

## 2.0.0 - 2026-10-19

### Features
- Replace the desktop application with the Flutter production workspace, including typed immutable automation and shader graphs, overlays, profiles, queues and Stream Plans.
- Add integrated Twitch and YouTube workspaces, remote dashboards, viewer data, local audio and Bluetooth heart-rate workflows.

### Fixes
- Preserve graph history, clipboard dependencies and execution traces across editing, saving and reopening documents.
- Reject unsupported document formats without silently overwriting them.
- Restore overlay subscriptions and pending-call handling after browser reconnects.

### Refactors
- Remove the Electron/Vue desktop runtime while retaining the browser overlay required by OBS.

### Docs
- Align the product inventory and live-service verification boundaries with unsigned Windows packaging.
- Explain parallel Windows gates, single-build native fixtures and exact-commit CI reuse during release, with measured baseline timings.
- Document unsigned Windows distribution and the publishing credentials still required for manual releases.
- Consolidate historical audits into maintained architecture, testing, product-status and Streamer.bot comparison documents.
- Document contribution rules and isolated testing requirements in AGENTS.md.
- Clarify Twitch Public OAuth setup and remove stale test-count claims from the node-testing guide.

### CI & Build
- Wait for confirmed Twitch keepalive reconnection in tests, avoiding a fixed wall-clock race while verifying the timeout cause and deadline.
- Keep unsigned package proofs compatible with Windows PowerShell build-hook diagnostics while still failing on updater errors.
- Reuse successful CI only for the exact trusted main commit during release; run fresh validation whenever that proof is absent or incomplete.
- Compile native lifecycle tests once and capture their visual fixtures in the same run, preserving all existing scenarios and visual tolerances.
- Publish unsigned Windows packages without requiring signing credentials, while retaining application and updater proofs before publication.
- Wait for asynchronous resource-list updates in native create/delete tests instead of relying on fixed frame delays.
- Handle Dart build-hook diagnostics in the local Windows PowerShell signing proof while preserving updater failure exit checks.
- Verify the production Debug executable before native integration tests replace its entrypoint, and check contract parity before expensive native builds.
- Pin the historical contract comparison to its immutable commit so clean CI checkouts do not require local-only tags.
- Scroll first-run setup controls into view during native tests on smaller Windows runner screens.
- Make releases manual from main with conventional-commit version selection, curated notes, dry-run and immutable-tag asset rebuilds.
- Keep Windows releases as drafts until packaging and updater smoke tests pass; manual package proofs use the same protected release environment.
- Align the Flutter SDK and required CI checks with the supported development environment.
- Use current maintained workflow actions and cancel superseded CI runs without cancelling releases.
- Remove dependency-update rules for the retired semantic-release tooling.
- Pin the published graph packages and re-review inspector screenshot baselines for Flutter 3.47.7 without relaxing visual tolerances.

## Published history

Earlier releases and their notes remain available on [GitHub Releases](https://github.com/saitatter/sai-showrunner/releases).
The Unreleased section records development after the latest published version.
