import "./chat-dock.css"

type UserProfile = {userId:string; name:string; login:string; avatarUrl?:string; badges:{title:string;role:string;imageUrl?:string}[]}
type Message = { profile?: UserProfile; quickActions: {id:string;label:string}[]; identity: string; platform: string; viewerName: string; message: string; isOwner: boolean; deleted: boolean; parts?: {text:string; imageUrl?:string}[]; highlighted?: boolean; time?: string; isModerator?: boolean }
type FeedEvent = { eventId: string; eventType: string; platform: string; viewerId: string; viewerName: string; message: string; time: string }
type ConfiguredAction = { id: string; label: string; scope: string; platforms: string[]; icon: string; color: string }
let configuredActions: ConfiguredAction[] = []
let events: FeedEvent[] = []
let pausedEventIds: Set<string> | undefined
type Emote = { name: string; text: string }
type Preferences = { fontSize: number; font: string; timestamps: boolean; newestFirst: boolean; alternatingRows: boolean; platformIcons: boolean; roleBadges: boolean }
let preferences: Preferences = { fontSize: 14, font: "system", timestamps: false, newestFirst: false, alternatingRows: false, platformIcons: true, roleBadges: true }
let storedPreferences: Record<string, unknown> | undefined
type Completion = { text: string; label: string; kind: string }
const element = <T extends HTMLElement>(id: string) => document.getElementById(id) as T
const history = element<HTMLElement>("messages")
const status = element<HTMLElement>("status")
const input = element<HTMLInputElement>("message")
const platform = element<HTMLSelectElement>("platform")
const account = element<HTMLSelectElement>("account")
const kickAccount = element<HTMLSelectElement>("kick-account")
function destinations(): string[] {
  if (platform.value === "all") return ["twitch", "youtube"]
  if (platform.value === "every") return ["twitch", "youtube", "kick"]
  return platform.value.split("+")
}
function updateAccounts() {
  account.hidden = !destinations().includes("twitch")
  kickAccount.hidden = !destinations().includes("kick")
}
function sender(target: string): string {
  return target === "twitch" ? account.value : target === "kick" ? kickAccount.value : "broadcaster"
}
function selectFailed(targets: string[]) {
  if (targets.length === 3) platform.value = "every"
  else if (targets.includes("twitch") && targets.includes("youtube")) platform.value = "all"
  else platform.value = ["twitch", "youtube", "kick"].filter(name => targets.includes(name)).join("+")
  updateAccounts()
}
const profileDialog = document.createElement("dialog")
profileDialog.setAttribute("aria-label", "User profile")
document.body.append(profileDialog)
function publicProfileImage(url: string | undefined, cssClass: string, title: string, fallback = "") {
  try {
    const parsed = new URL(url ?? "")
    if (parsed.protocol !== "https:" || parsed.username || parsed.password ||
        (parsed.port && parsed.port !== "443") ||
        !["static-cdn.jtvnw.net", "yt3.ggpht.com", "yt4.ggpht.com", "yt3.googleusercontent.com", "kick.com", "files.kick.com"].includes(parsed.hostname)) return
    const image = document.createElement("img"); image.src = parsed.href; image.className = cssClass; image.alt = title; image.title = title; image.referrerPolicy = "no-referrer"
    image.addEventListener("error", () => image.replaceWith(document.createTextNode(fallback)), {once:true})
    return image
  } catch { return }
}
// Escaped, so that no editor or tool can replace them with question marks.
const roleGlyphs: Record<string, string> = {broadcaster:"\u{1F4E2}", moderator:"\u{1F6E1}\uFE0F", vip:"\u{1F48E}", subscriber:"\u2605", founder:"\u2605", bot:"\u{1F916}"}
function appendProfileBadges(parent: HTMLElement, profile?: UserProfile) {
  for (const badge of profile?.badges ?? []) {
    const wrapper = document.createElement("span"); wrapper.className = "role-badge"; wrapper.title = badge.title
    const glyph = roleGlyphs[badge.role] ?? "\u2713"
    wrapper.append(publicProfileImage(badge.imageUrl, "badge", badge.title, glyph) ?? document.createTextNode(glyph))
    parent.append(wrapper)
  }
}
function renderProfile(profile: UserProfile, platform: string) {
  profileDialog.replaceChildren()
  const avatar = publicProfileImage(profile.avatarUrl, "profile-avatar", `Avatar for ${profile.name}`)
  if (avatar) profileDialog.append(avatar)
  const name = document.createElement("h2"); name.textContent = profile.name
  const identity = document.createElement("p"); identity.textContent = `${platform}: ${profile.userId}${profile.login ? ` (@${profile.login})` : ""}`
  const badges = document.createElement("div"); appendProfileBadges(badges, profile)
  const close = document.createElement("button"); close.type = "button"; close.textContent = "Close"; close.addEventListener("click", () => profileDialog.close())
  profileDialog.append(name, identity, badges, close)
}
async function showUserProfile(message: Message) {
  const identity = message.identity
  profileDialog.dataset.identity = identity
  renderProfile(message.profile ?? {userId:userKey(message).split(":").slice(1).join(":"),name:message.viewerName,login:"",badges:[]}, message.platform)
  if (!profileDialog.open) profileDialog.showModal()
  try {
    const result = await request("/api/profile", {identity}) as {profile:UserProfile;status:string}
    if (profileDialog.open && profileDialog.dataset.identity === identity) {
      renderProfile(result.profile, message.platform)
      if (result.status === "unavailable") {
        const hint = document.createElement("p"); hint.textContent = "Public profile unavailable. Check the connection and retry."; profileDialog.append(hint)
      }
    }
  } catch { if (profileDialog.open && profileDialog.dataset.identity === identity) status.textContent = "Public profile unavailable." }
}
const filter = element<HTMLSelectElement>("filter")
const form = element<HTMLFormElement>("composer")
const token = location.hash.slice(1)
let messages: Message[] = []
let emotes: Emote[] = []
let completions: Record<string, Completion[]> = {}
let candidates: Completion[] = []
let selectedCompletion = 0
let pausedIdentities: Set<string> | undefined
let userIdentity: string | undefined
const userKey = (message: Message) => `${message.platform}:${(message as Message & { viewerId?: string }).viewerId ?? ""}`

function requestError(response: Response) {
  return new Error(response.status === 401 ? "Re-copy the OBS dock URL from ShowRunner Chat." : "Chat operation failed. Check the connection and permissions in ShowRunner.")
}
async function request(path: string, body: unknown) {
  const response = await fetch(path, { method: "POST", headers: { "x-showrunner-chat": token, "Content-Type": "application/json" }, body: JSON.stringify(body) })
  if (!response.ok) throw requestError(response)
  return response.json()
}
function eventRow(event: FeedEvent, configured: ConfiguredAction[]) {
  const row = document.createElement("article"), title = document.createElement("strong"), text = document.createElement("p")
  title.textContent = `${event.platform} - ${event.eventType} - ${event.viewerName}`; text.textContent = event.message
  row.append(title, text)
  for (const action of configured.filter(a => a.platforms.includes(event.platform))) {
    const button = document.createElement("button"); button.type = "button"; button.textContent = action.label; button.dataset.color = action.color
    button.addEventListener("click", async () => { button.disabled = true
      try { await request("/api/configured-action", {id:action.id, platform:event.platform, eventId:event.eventId}); status.textContent = "Action queued." }
      catch (error) { status.textContent = String(error) } finally { button.disabled = false }
    }); row.append(button)
  }
  return row
}
function messageRow(message: Message, configured: ConfiguredAction[]) {
  const row = document.createElement("article")
  row.classList.toggle("highlighted", message.highlighted === true)
  const title = document.createElement("strong")
  title.textContent = `${preferences.timestamps && message.time ? new Date(message.time).toLocaleTimeString() + " " : ""}${preferences.platformIcons ? message.platform + " - " : ""}${message.viewerName}`
  const avatar = publicProfileImage(message.profile?.avatarUrl, "chat-avatar", `Avatar for ${message.viewerName}`)
  if (avatar) title.prepend(avatar)
  if (preferences.roleBadges) appendProfileBadges(title, message.profile)
  const text = document.createElement("p")
  if (message.deleted) text.textContent = "Message deleted"
  else if (message.parts) {
    for (const part of message.parts) {
      let url: URL | undefined
      try { if (part.imageUrl) url = new URL(part.imageUrl) } catch { /* text fallback */ }
      if (url && url.protocol === "https:" && !url.username && !url.password && (!url.port || url.port === "443") &&
          ["static-cdn.jtvnw.net", "cdn.betterttv.net", "cdn.frankerfacez.com", "cdn.7tv.app", "cdn.7tv.io"].includes(url.hostname)) {
        const image = document.createElement("img"); image.src = url.href; image.alt = part.text; image.title = part.text
        image.referrerPolicy = "no-referrer"; image.className = "emote"
        image.addEventListener("error", () => image.replaceWith(document.createTextNode(part.text)), {once:true})
        text.append(image)
      } else text.append(document.createTextNode(part.text))
    }
  } else text.textContent = message.message
  const actions = document.createElement("select")
  actions.setAttribute("aria-label", "Message actions")
  for (const [value, label] of [["", "Actions"], ["reply", "Reply"], ["copy", "Copy message"], ["user", "Show messages from user"], ["profile", "User profile"], ...message.quickActions.map(a => [a.id, a.label])]) {
    const option = document.createElement("option"); option.value = value; option.textContent = label; actions.append(option)
  }
  for (const action of configured.filter(a => a.platforms.includes(message.platform) && !message.deleted)) {
    const option = document.createElement("option"); option.value = `configured:${action.id}`; option.textContent = `${action.scope}: ${action.label}`; actions.append(option)
  }
  actions.addEventListener("change", async () => {
    const action = actions.value; actions.value = ""
    if (action.startsWith("configured:")) {
      actions.disabled = true
      try { await request("/api/configured-action", {id:action.slice("configured:".length), platform:message.platform, identity:message.identity}); status.textContent = "Action queued." }
      catch (error) { status.textContent = String(error) } finally { actions.disabled = false }
      return
    }
    if (action === "reply") { platform.value = message.platform; updateAccounts(); input.value = `@${message.viewerName} `; input.focus(); return }
    if (action === "profile") { await showUserProfile(message); return }
    if (action === "user") { userIdentity = userKey(message); render(); return }
    if (action === "copy") {
      try { await navigator.clipboard.writeText(message.message); status.textContent = "Message copied." }
      catch { status.textContent = "Clipboard unavailable. Select and copy the message text." }
      return
    }
    if (!action || !confirm(`${actions.querySelector(`option[value="${action}"]`)?.textContent}: ${message.viewerName}?`)) return
    const reason = action === "warnUser" ? prompt("Warning reason (up to 500 characters)") : undefined
    if (action === "warnUser" && (!reason?.trim() || reason.length > 500)) return
    try { await request("/api/action", { identity: message.identity, action, ...(reason ? {reason:reason.trim()} : {}) }); status.textContent = "Action sent." } catch (error) { status.textContent = String(error) }
  })
  row.append(title, actions, text)
  return row
}
type Row = { id: string; key: string; build: () => HTMLElement }
let rows = new Map<string, { key: string; row: HTMLElement }>()
// Rows whose content did not change keep their element, so a busy chat neither
// rebuilds the whole history nor closes a menu that is open in one of them.
function showRows(wanted: Row[]) {
  const next = new Map<string, { key: string; row: HTMLElement }>()
  const order: HTMLElement[] = []
  for (const {id, key, build} of wanted) {
    let unique = id
    for (let copy = 2; next.has(unique); copy++) unique = `${id} ${copy}`
    const known = rows.get(unique)
    const entry = known?.key === key ? known : { key, row: build() }
    next.set(unique, entry); order.push(entry.row)
  }
  const kept = new Set<Element>(order)
  for (const child of [...history.children]) if (!kept.has(child)) child.remove()
  let position = history.firstElementChild
  for (const row of order) {
    if (row === position) position = position.nextElementSibling
    else history.insertBefore(row, position)
  }
  rows = next
}
let shownGlobals = ""
function renderGlobalActions() {
  const actions = configuredActions.filter(a => a.scope === "global" && a.platforms.includes(platform.value))
  const key = JSON.stringify([platform.value, actions])
  if (key === shownGlobals) return
  shownGlobals = key
  const globals = element("global-actions"); globals.replaceChildren()
  for (const action of actions) {
    const button = document.createElement("button"); button.type = "button"; button.textContent = action.label
    button.dataset.color = action.color; button.title = `Run ${action.label}`
    button.addEventListener("click", async () => { button.disabled = true
      try { await request("/api/configured-action", {id:action.id, platform:platform.value}); status.textContent = "Action queued." }
      catch (error) { status.textContent = String(error) } finally { button.disabled = false }
    }); globals.append(button)
  }
}
function render() {
  const atBottom = history.scrollHeight - history.scrollTop - history.clientHeight < 50
  renderGlobalActions()
  history.style.fontSize = `${preferences.fontSize}px`
  history.style.fontFamily = preferences.font === "system" ? "system-ui, sans-serif" : preferences.font
  history.classList.toggle("alternating", preferences.alternatingRows)
  if (element<HTMLSelectElement>("view").value === "events") {
    const visible = events.filter(e => (!filter.value || e.platform === filter.value) && (!pausedEventIds || pausedEventIds.has(e.eventId)) && (!userIdentity || `${e.platform}:${e.viewerId}` === userIdentity))
    if (preferences.newestFirst) visible.reverse()
    const actions = configuredActions.filter(a => a.scope === "event")
    showRows(visible.map(event => ({ id: `event ${event.eventId}`, key: JSON.stringify([event, actions]), build: () => eventRow(event, actions) })))
    return
  }
  const visible = messages.filter(m => (!filter.value || m.platform === filter.value) && (!pausedIdentities || pausedIdentities.has(m.identity)) && (!userIdentity || userKey(m) === userIdentity))
  if (preferences.newestFirst) visible.reverse()
  const actions = configuredActions.filter(a => ["message", "user"].includes(a.scope))
  const shown = [preferences.timestamps, preferences.platformIcons, preferences.roleBadges, actions]
  showRows(visible.map(message => ({ id: `message ${message.identity}`, key: JSON.stringify([message, shown]), build: () => messageRow(message, actions) })))
  if (atBottom && !preferences.newestFirst) history.scrollTop = history.scrollHeight
}
element("view").addEventListener("change", render)
filter.addEventListener("change", () => { userIdentity = undefined; render() })
function insertCompletion(index: number) {
  const completion = candidates[index]
  if (!completion) return
  const cursor = input.selectionStart ?? input.value.length
  const word = input.value.slice(0, cursor).split(/\s/).at(-1) ?? ""
  input.setRangeText(`${completion.text} `, cursor - word.length, cursor, "end")
  candidates = []; element("emotes").replaceChildren(); input.focus()
}
function suggest(reset = true) {
  if (reset) selectedCompletion = 0
  const suggestions = element("emotes"); suggestions.replaceChildren()
  const cursor = input.selectionStart ?? input.value.length
  const before = input.value.slice(0, cursor)
  const word = before.split(/\s/).at(-1) ?? ""
  const first = !/\s/.test(before.trimStart())
  const available = completions[platform.value] ?? emotes
    .filter(e => platform.value === "twitch" || e.name.startsWith(":"))
    .map(e => ({ ...e, label: e.name, kind: "emote" }))
  candidates = input.selectionStart === input.selectionEnd && word && (word.length >= 2 || word === "!" || word === "/")
    ? available.filter(e => (e.kind === "emote" || first) && (e.kind === "emote" ? e.label : e.text).toLowerCase().startsWith(word.toLowerCase())).slice(0, 12) : []
  selectedCompletion = candidates.length ? (selectedCompletion + candidates.length) % candidates.length : 0
  for (const [index, item] of candidates.entries()) {
    const button = document.createElement("button"); button.type = "button"; button.textContent = item.label
    button.setAttribute("aria-pressed", String(index === selectedCompletion))
    button.addEventListener("click", () => insertCompletion(index)); suggestions.append(button)
  }
}
input.addEventListener("input", () => suggest())
platform.addEventListener("change", () => { updateAccounts(); suggest(); render() })
input.addEventListener("keydown", event => {
  if (!candidates.length) return
  if (event.key === "Tab" || event.key === "Enter") { event.preventDefault(); insertCompletion(selectedCompletion) }
  if (event.key === "ArrowDown" || event.key === "ArrowUp") {
    event.preventDefault(); selectedCompletion += event.key === "ArrowDown" ? 1 : -1; suggest(false)
  }
})
form.addEventListener("submit", async event => {
  event.preventDefault()
  const button = form.querySelector("button")!; button.disabled = true
  const sentText = input.value
  try {
    switch (sentText.trim()) {
      case "/clear": await request("/api/clear", {}); messages = []; render(); status.textContent = "Local history cleared."; break
      case "/pause": pausedIdentities = new Set(messages.map(m => m.identity)); pausedEventIds = new Set(events.map(e => e.eventId)); render(); status.textContent = "View paused. Use /resume to show incoming messages."; break
      case "/resume": pausedIdentities = undefined; pausedEventIds = undefined; render(); status.textContent = "View resumed."; break
      default: {
        if (destinations().length > 1) {
          const result = await request("/api/send-many", {
            targets: Object.fromEntries(destinations().map(target => [target, sender(target)])), message: sentText,
          }) as {ok: boolean; delivered: Record<string, boolean>}
          status.textContent = Object.entries(result.delivered).map(([name, ok]) => `${name}: ${ok ? "sent" : "failed"}`).join("; ")
          if (!result.ok) {
            const failed = Object.entries(result.delivered).filter(([, ok]) => !ok).map(([name]) => name)
            selectFailed(failed)
            status.textContent += ". Retry sends only to failed destinations."
            return
          }
        } else {
          await request("/api/send", { platform: platform.value, message: sentText,
            account: sender(platform.value) })
          status.textContent = "Message sent."
        }
      }
    }
    if (input.value === sentText) input.value = ""
    suggest()
  }
  catch (error) { status.textContent = String(error) }
  finally { button.disabled = false }
})
let chatTag = "", catalog = ""
/** Reads the chat, or nothing when it is the same as in the previous answer. */
async function readChat() {
  const response = await fetch("/api/chat", { cache: "no-store", headers: { "x-showrunner-chat": token,
    ...(chatTag ? {"If-None-Match": chatTag} : {}), ...(catalog ? {"x-showrunner-catalog": catalog} : {}) } })
  if (response.status === 304) return
  if (!response.ok) throw requestError(response)
  return { tag: response.headers.get("ETag") ?? "", snapshot: await response.json() }
}
async function poll() {
  try {
    const answer = await readChat()
    if (answer) {
      show(answer.snapshot)
      chatTag = answer.tag
    }
    if (status.textContent?.startsWith("Error:")) status.textContent = "Connected."
  } catch (error) { status.textContent = String(error) }
  setTimeout(poll, 1000)
}
function show(snapshot: { messages: Message[]; emotes?: Emote[]; actions?: ConfiguredAction[]; events?: FeedEvent[]; preferences?: Preferences & Record<string, unknown>; completions?: Record<string, Completion[]>; catalog?: string }) {
  events = snapshot.events ?? []; configuredActions = snapshot.actions ?? []
  if (snapshot.preferences) { preferences = snapshot.preferences; storedPreferences = snapshot.preferences }
  // The catalog is left out while the one already loaded is current.
  if (snapshot.emotes) emotes = snapshot.emotes
  if (snapshot.completions) completions = snapshot.completions
  catalog = String(snapshot.catalog ?? "")
  messages = snapshot.messages
  render()
}
element("preferences-toggle").addEventListener("click", () => {
  const panel = element("preferences"); panel.hidden = !panel.hidden
  element("preferences-toggle").setAttribute("aria-expanded", String(!panel.hidden))
  element<HTMLSelectElement>("chat-font").value = preferences.font
  element<HTMLInputElement>("font-size").value = String(preferences.fontSize)
  element<HTMLInputElement>("timestamps").checked = preferences.timestamps
  element<HTMLInputElement>("newest-first").checked = preferences.newestFirst
  element<HTMLInputElement>("alternating-rows").checked = preferences.alternatingRows
})
element("save-preferences").addEventListener("click", async () => {
  if (!storedPreferences) { status.textContent = "Chat preferences have not loaded yet."; return }
  const size = element<HTMLInputElement>("font-size").valueAsNumber
  if (!Number.isFinite(size) || size < 10 || size > 28) { status.textContent = "Font size must be between 10 and 28."; return }
  const button = element<HTMLButtonElement>("save-preferences"); button.disabled = true
  try {
    await request("/api/preferences", { ...storedPreferences, fontSize: size, font: element<HTMLSelectElement>("chat-font").value,
      timestamps: element<HTMLInputElement>("timestamps").checked, newestFirst: element<HTMLInputElement>("newest-first").checked,
      alternatingRows: element<HTMLInputElement>("alternating-rows").checked })
    status.textContent = "Preferences saved."
  } catch (error) { status.textContent = String(error) }
  finally { button.disabled = false }
})
void poll()
