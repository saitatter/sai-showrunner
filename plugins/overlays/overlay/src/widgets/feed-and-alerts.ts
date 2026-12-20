import {
	OverlayEventMap,
	applyStyles,
	clearElement,
	createElement,
	toRgba,
} from "showrunner-overlay-core"
import { DomWidget, OverlayConfigObject, configWithDefaults, widgetFactory } from "./dom-widget"
import { UnifiedChatFeedSource } from "./unified-chat-source"

interface ChatFeedConfig extends OverlayConfigObject {
	source?: "automation" | "unifiedChat"
	platform?: "all" | "twitch" | "youtube" | "kick"
	fontFamily?: string
	fontSize?: number
	backgroundColor?: string
	backgroundOpacity?: number
	fadeTime?: number
	maxMessages?: number
	orientation?: "horizontal" | "vertical"
	twitchColor?: string
	youtubeColor?: string
	kickColor?: string
	showBadges?: boolean
}

interface PaidAlertConfig extends OverlayConfigObject {
	fontFamily?: string
	accentColor?: string
	backgroundColor?: string
	backgroundOpacity?: number
	duration?: number
	previewTitle?: string
	previewViewer?: string
	previewMessage?: string
	previewAmount?: string
	previewCurrency?: string
}

interface AlertMediaConfig {
	media?: string
	duration?: number
}

interface AlertConfig extends OverlayConfigObject {
	duration?: number
	media?: readonly AlertMediaConfig[]
}

type ChatMessage = OverlayEventMap["showrunner_chat_message"]

class ChatFeedWidget extends DomWidget<ChatFeedConfig> {
	private source?: UnifiedChatFeedSource
	private sourceKey = ""
	private messages: Required<ChatMessage>[] = []
	private readonly timers = new Set<number>()

	protected onMount(): void {
		this.onMessage("showrunner_chat_message", (message) => {
			if ((this.config.source ?? "automation") === "automation") this.addMessage(message)
		})
		this.syncSource()
		if (this.context.isEditor) {
			this.addMessage({ id: "sample-twitch", platform: "twitch", displayName: "ViewerName", message: "Approved Twitch message preview.", badges: ["sub"] })
			this.addMessage({ id: "sample-youtube", platform: "youtube", displayName: "Channel Member", message: "Approved YouTube message preview.", badges: ["member"] })
		}
	}

	update(config: ChatFeedConfig): void {
		super.update(config)
		this.syncSource()
	}

	private syncSource(): void {
		const mode = this.config.source ?? "automation"
		const key = mode === "unifiedChat" ? JSON.stringify([mode, this.config.platform ?? "all", this.config.maxMessages ?? 8, this.config.fadeTime ?? 10, this.config.showBadges ?? true]) : mode
		if (key === this.sourceKey || this.context.isEditor) return
		this.sourceKey = key
		this.source?.stop()
		this.source = undefined
		delete this.container.dataset.chatStatus
		for (const timer of this.timers) window.clearTimeout(timer)
		this.timers.clear()
		this.messages = []
		if (this.config.source === "unifiedChat") {
			this.source = new UnifiedChatFeedSource(this.context.overlayId, this.context.widgetId, messages => {
				this.messages = messages.map(message => this.entry(message))
				this.render()
			}, status => { this.container.dataset.chatStatus = status })
			this.source.start()
		}
		this.render()
	}

	protected onDestroy(): void {
		this.source?.stop()
		this.source = undefined
		for (const timer of this.timers) window.clearTimeout(timer)
		this.timers.clear()
	}

	private addMessage(message: ChatMessage): void {
		const current = this.context.bridge.getConfig()
		if (!this.context.isEditor && message.targetOverlayId && message.targetOverlayId !== this.context.overlayId) return
		if (!this.context.isEditor && message.targetWidgetId && message.targetWidgetId !== current.id) return
		const entry = this.entry(message)
		const max = Math.max(1, Math.min(200, Number(this.config.maxMessages) || 8))
		this.messages.unshift(entry)
		this.messages = this.messages.slice(0, max)
		const fadeMs = Math.max(0, Math.min(86400, Number(this.config.fadeTime) || 0)) * 1000
		if (fadeMs && !this.context.isEditor) {
			const timer = window.setTimeout(() => {
				this.messages = this.messages.filter((item) => item.id !== entry.id)
				this.timers.delete(timer)
				this.render()
			}, fadeMs)
			this.timers.add(timer)
		}
		this.render()
	}

	private entry(message: ChatMessage): Required<ChatMessage> {
		return {
			id: String(message.id || `${Date.now()}-${Math.random()}`),
			platform: String(message.platform || "unknown").toLowerCase(),
			user: String(message.user || message.username || message.displayName || "unknown"),
			username: String(message.username || message.user || message.displayName || "unknown"),
			displayName: String(message.displayName || message.username || message.user || "unknown"),
			message: String(message.message || message.text || ""),
			text: String(message.text || message.message || ""),
			badges: Array.isArray(message.badges) ? message.badges : String(message.badges || "").split(",").map((badge) => badge.trim()).filter(Boolean),
			targetOverlayId: String(message.targetOverlayId || ""),
			targetWidgetId: String(message.targetWidgetId || ""),
		} satisfies Required<ChatMessage>
	}

	protected render(): void {
		const config = configWithDefaults(this.config, {
			fontFamily: "Inter, Arial, sans-serif", fontSize: 24, backgroundColor: "#0d1117", backgroundOpacity: 0.72,
			maxMessages: 8, orientation: "horizontal", twitchColor: "#9146ff", youtubeColor: "#ff0033", kickColor: "#53fc18", showBadges: true,
		})
		const root = createElement("div", `chat-feed chat-feed--${config.orientation}`)
		applyStyles(root, { fontFamily: config.fontFamily, fontSize: `${config.fontSize}px` })
		for (const entry of this.messages.slice(0, Math.max(1, Math.min(200, Number(config.maxMessages) || 8)))) {
			const article = createElement("article", "chat-feed__message")
			article.dataset.platform = entry.platform
			applyStyles(article, { background: toRgba(config.backgroundColor, config.backgroundOpacity), borderLeftColor: entry.platform === "youtube" ? config.youtubeColor : entry.platform === "kick" ? config.kickColor : config.twitchColor })
			const meta = createElement("div", "chat-feed__meta")
			const marker = createElement("span", "chat-feed__platform")
			applyStyles(marker, { backgroundColor: entry.platform === "youtube" ? config.youtubeColor : entry.platform === "kick" ? config.kickColor : config.twitchColor })
			meta.append(marker)
			if (config.showBadges) {
				const badges = createElement("span", "chat-feed__badges")
				for (const badge of entry.badges) {
					const badgeElement = createElement("span", "chat-feed__badge")
					badgeElement.textContent = badge
					badges.append(badgeElement)
				}
				meta.append(badges)
			}
			const name = createElement("strong")
			name.textContent = entry.displayName
			meta.append(name)
			const body = createElement("p")
			body.textContent = entry.message
			article.append(meta, body)
			root.append(article)
		}
		clearElement(this.container)
		this.container.append(root)
	}
}

export const chatFeedWidget = widgetFactory("chatFeed", () => new ChatFeedWidget())

type PaidAlertEvent = OverlayEventMap["showrunner_paid_alert"]

class PaidAlertWidget extends DomWidget<PaidAlertConfig> {
	private active?: PaidAlertEvent
	private timer?: number

	protected onMount(): void {
		this.onMessage("showrunner_paid_alert", (message) => this.show(message))
		if (this.context.isEditor) this.show({ displayName: this.config.previewViewer, title: this.config.previewTitle, message: this.config.previewMessage, amount: this.config.previewAmount, currency: this.config.previewCurrency })
	}

	private show(message: PaidAlertEvent): void {
		if (!this.context.isEditor && message.targetOverlayId && message.targetOverlayId !== this.context.overlayId) return
		if (!this.context.isEditor && message.targetWidgetId && message.targetWidgetId !== this.context.bridge.getConfig().id) return
		this.active = message
		if (this.timer) window.clearTimeout(this.timer)
		if (!this.context.isEditor) this.timer = window.setTimeout(() => { this.active = undefined; this.render() }, Math.max(1, Number(this.config.duration) || 7) * 1000)
		this.render()
	}

	protected onDestroy(): void { if (this.timer) window.clearTimeout(this.timer) }

	protected render(): void {
		const config = configWithDefaults(this.config, { fontFamily: "Inter, Arial, sans-serif", accentColor: "#ffd166", backgroundColor: "#131313", backgroundOpacity: 0.86, previewTitle: "Super Chat", previewViewer: "Supporter", previewMessage: "Thanks for the stream!", previewAmount: "10.00", previewCurrency: "USD" })
		const root = createElement("div", `paid-alert${this.active ? " active" : ""}`)
		applyStyles(root, { fontFamily: config.fontFamily, background: toRgba(config.backgroundColor, config.backgroundOpacity), borderColor: config.accentColor })
		const icon = createElement("div", "paid-alert__icon"); icon.textContent = "★"
		const body = createElement("div", "paid-alert__body")
		const title = createElement("strong"); title.textContent = this.active?.title || config.previewTitle
		const viewer = createElement("span"); viewer.textContent = this.active?.displayName || config.previewViewer
		const message = createElement("p"); message.textContent = this.active?.message || config.previewMessage
		body.append(title, viewer, message)
		const amount = createElement("div", "paid-alert__amount"); amount.textContent = `${this.active?.amount || config.previewAmount} ${this.active?.currency || config.previewCurrency}`
		root.append(createElement("div", "paid-alert__shine"), icon, body, amount)
		clearElement(this.container); this.container.append(root)
	}
}

export const paidAlertWidget = widgetFactory("paidAlert", () => new PaidAlertWidget())

class AlertWidget extends DomWidget<AlertConfig> {
	private title = "Title"; private message = "Message"; private media?: string; private timer?: number

	protected onMount(): void {
		this.onCommand("showAlert", (args) => { const [title, message, _color, index] = args; return this.show(String(title), String(message), Number(index) || 0) })
		if (this.context.isEditor) this.show("Title", "Message", 0)
	}

	private show(title: string, message: string, mediaIndex: number): number {
		this.title = title; this.message = message
		const option = this.config.media?.[mediaIndex]
		this.media = option?.media
		if (this.timer) window.clearTimeout(this.timer)
		const duration = Number(option?.duration ?? this.config.duration ?? 4)
		if (!this.context.isEditor) this.timer = window.setTimeout(() => { this.media = undefined; this.render() }, duration * 1000)
		this.render(); return duration
	}

	protected onDestroy(): void { if (this.timer) window.clearTimeout(this.timer) }

	protected render(): void {
		const root = createElement("div", "alert-widget")
		if (this.media) {
			const media = /\.(webm|mp4|ogg)$/i.test(this.media) ? createElement("video") : createElement("img")
			media.className = "alert-widget__media"; media.src = this.context.mediaUrl(this.media); if (media instanceof HTMLVideoElement) { media.autoplay = true; media.muted = this.context.isEditor; media.loop = true }
			root.append(media)
		}
		const title = createElement("strong"); title.textContent = this.title
		const message = createElement("span"); message.textContent = this.message
		root.append(title, message)
		clearElement(this.container); this.container.append(root)
	}
}

export const alertWidget = widgetFactory("alert", () => new AlertWidget())
