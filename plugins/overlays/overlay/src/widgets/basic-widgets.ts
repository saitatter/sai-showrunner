import {
	OverlayEventMap,
	ViewerDataRow,
	applyStyles,
	clearElement,
	createElement,
	toRgba,
} from "showrunner-overlay-core"
import {
	OverlayBlockStyle,
	OverlayTextAlignment,
	OverlayTextStyle,
	getBackgroundCSS,
	getBorderCSS,
	getBorderRadiusCSS,
	getOutlineCSS,
	type WidgetBackgroundStyle,
	type WidgetBorderRadius,
	type WidgetBorderStyle,
	type WidgetOutlineStyle,
} from "showrunner-plugin-overlays-shared"
import { DomWidget, OverlayConfigObject, configWithDefaults, widgetFactory } from "./dom-widget"

interface LabelConfig extends OverlayConfigObject {
	message?: string
	font?: OverlayTextStyle
	textAlign?: OverlayTextAlignment
	block?: OverlayBlockStyle
}

interface BarConfig extends OverlayConfigObject {
	value?: number
	target?: number
	direction?: "Right" | "Left" | "Up" | "Down"
	outerRadius?: WidgetBorderRadius
	backgroundStyle?: WidgetBackgroundStyle
	outline?: Partial<WidgetOutlineStyle>
	fillStyle?: WidgetBackgroundStyle
	fillLine?: WidgetOutlineStyle
}

interface SceneBannerConfig extends OverlayConfigObject {
	fontFamily?: string
	accentColor?: string
	backgroundColor?: string
	backgroundOpacity?: number
	duration?: number
	previewTitle?: string
	previewSubtitle?: string
}

interface LeaderboardVariableConfig {
	variable?: string
	font?: OverlayTextStyle
	textAlign?: OverlayTextAlignment
	background?: WidgetBackgroundStyle
	block?: OverlayBlockStyle
}

interface LeaderboardConfig extends OverlayConfigObject {
	count?: number
	sortBy?: string
	sortOrder?: number
	variables?: readonly LeaderboardVariableConfig[]
	nameFont?: OverlayTextStyle
	nameTextAlign?: OverlayTextAlignment
	nameBackground?: WidgetBackgroundStyle
	nameBlock?: OverlayBlockStyle
}

class LabelWidget extends DomWidget<LabelConfig> {
	protected render(): void {
		clearElement(this.container)
		const config = configWithDefaults(this.config, {
			message: "Label",
			font: OverlayTextStyle.factoryCreate(),
			textAlign: OverlayTextAlignment.factoryCreate(),
			block: OverlayBlockStyle.factoryCreate(),
		})
		const outer = createElement("div", "overlay-label")
		applyStyles(outer, { ...OverlayTextStyle.toCSSProperties(config.font), ...OverlayBlockStyle.toCSSProperties(config.block) })
		const text = createElement("div")
		text.textContent = String(config.message ?? "")
		applyStyles(text, { width: "100%", whiteSpace: "break-spaces", ...OverlayTextAlignment.toCSSProperties(config.textAlign) })
		outer.append(text)
		this.container.append(outer)
	}
}

export const labelWidget = widgetFactory("label", () => new LabelWidget())

class BarWidget extends DomWidget<BarConfig> {
	protected render(): void {
		clearElement(this.container)
		const config = configWithDefaults(this.config, {
			value: 25,
			target: 100,
			direction: "Right",
			outerRadius: {},
			backgroundStyle: { color: "#222", elements: [] },
			outline: {},
			fillStyle: { color: "#42d392", elements: [] },
		})
		const outer = createElement("div", "outer-bar")
		const inner = createElement("div", "inner-bar")
		const vertical = config.direction === "Up" || config.direction === "Down"
		const reverse = config.direction === "Left" || config.direction === "Up"
		const ratio = Math.max(0, Math.min(1, Number(config.value) / (Number(config.target) || 1))) * 100
		applyStyles(outer, {
			flexDirection: vertical ? (reverse ? "column-reverse" : "column") : reverse ? "row-reverse" : "row",
			...getBorderRadiusCSS(config.outerRadius),
			...getBackgroundCSS(config.backgroundStyle, (file) => this.context.mediaUrl(file)),
			...getOutlineCSS(config.outline),
		})
		applyStyles(inner, {
			...(vertical ? { height: `${ratio}%`, width: "100%" } : { width: `${ratio}%`, height: "100%" }),
			...getBackgroundCSS(config.fillStyle, (file) => this.context.mediaUrl(file)),
		})
		const border: Partial<WidgetBorderStyle> = {}
		if (vertical) border[reverse ? "top" : "bottom"] = config.fillLine
		else border[reverse ? "left" : "right"] = config.fillLine
		applyStyles(inner, getBorderCSS(border))
		outer.append(inner)
		this.container.append(outer)
	}
}

export const barWidget = widgetFactory("bar", () => new BarWidget())

type SceneEvent = OverlayEventMap["showrunner_scene_event"]

class SceneBannerWidget extends DomWidget<SceneBannerConfig> {
	private active?: SceneEvent
	private timer?: number

	protected onMount(): void {
		this.onMessage("showrunner_scene_event", (event) => {
			if (event?.type === "scene.end") { this.active = undefined; this.render(); return }
			if (!this.context.isEditor && event?.targetOverlayId && event.targetOverlayId !== this.context.overlayId) return
			if (!this.context.isEditor && event?.targetWidgetId && event.targetWidgetId !== this.context.bridge.getConfig().id) return
			this.active = event
			if (this.timer) window.clearTimeout(this.timer)
			if (!this.context.isEditor) this.timer = window.setTimeout(() => { this.active = undefined; this.render() }, Math.max(1, Number(this.config.duration) || 6) * 1000)
			this.render()
		})
		if (this.context.isEditor) this.active = { title: this.config.previewTitle, subtitle: this.config.previewSubtitle, accentColor: this.config.accentColor }
	}

	protected onDestroy(): void { if (this.timer) window.clearTimeout(this.timer) }

	protected render(): void {
		const config = configWithDefaults(this.config, { fontFamily: "Inter, Arial, sans-serif", accentColor: "#9146ff", backgroundColor: "#101010", backgroundOpacity: 0.82, previewTitle: "Starting Soon", previewSubtitle: "Scene automation preview" })
		const root = createElement("div", `scene-banner${this.active ? " active" : ""}`)
		const accent = this.active?.accentColor || config.accentColor
		applyStyles(root, { fontFamily: config.fontFamily, background: toRgba(config.backgroundColor, config.backgroundOpacity), borderColor: accent })
		const rule = createElement("div", "scene-banner__rule"); applyStyles(rule, { backgroundColor: accent })
		const content = createElement("div")
		const title = createElement("strong"); title.textContent = this.active?.title || config.previewTitle
		const subtitle = createElement("span"); subtitle.textContent = this.active?.subtitle || config.previewSubtitle
		content.append(title, subtitle); root.append(rule, content)
		clearElement(this.container); this.container.append(root)
	}
}

export const sceneBannerWidget = widgetFactory("sceneBanner", () => new SceneBannerWidget())

class LeaderboardWidget extends DomWidget<LeaderboardConfig> {
	private rows: ViewerDataRow[] = []
	protected onMount(): void {
		const reload = async () => { this.rows = await this.context.viewerData.query(0, Number(this.config.count) || 10, this.config.sortBy, Number(this.config.sortOrder) || -1); this.render() }
		void reload()
		this.context.viewerData.observe({ onNewViewerData: () => void reload(), onViewerDataChanged: () => void reload(), onViewerDataRemoved: () => void reload() })
	}

	protected render(): void {
		const config = configWithDefaults(this.config, { variables: [] as readonly LeaderboardVariableConfig[], sortBy: "", sortOrder: -1, count: 10, nameFont: OverlayTextStyle.factoryCreate(), nameTextAlign: OverlayTextAlignment.factoryCreate(), nameBackground: { elements: [] }, nameBlock: OverlayBlockStyle.factoryCreate() })
		const table = createElement("table", "leaderboard")
		for (const row of this.rows.slice(0, Math.max(1, Number(config.count) || 10))) {
			const tr = createElement("tr"); const name = createElement("td"); name.textContent = String(row["twitch_name"] ?? row.name ?? row.twitch ?? ""); applyStyles(name, { ...OverlayTextStyle.toCSSProperties(config.nameFont), ...OverlayBlockStyle.toCSSPadding(config.nameBlock), ...OverlayTextAlignment.toCSSProperties(config.nameTextAlign), ...getBackgroundCSS(config.nameBackground, (file) => this.context.mediaUrl(file)) }); tr.append(name)
			for (const variable of config.variables ?? []) { const td = createElement("td"); td.textContent = String(row[variable.variable ?? ""] ?? ""); applyStyles(td, { ...OverlayTextStyle.toCSSProperties(variable.font), ...OverlayBlockStyle.toCSSPadding(variable.block), ...OverlayTextAlignment.toCSSProperties(variable.textAlign), ...getBackgroundCSS(variable.background, (file) => this.context.mediaUrl(file)) }); tr.append(td) }
			table.append(tr)
		}
		const root = createElement("div", "table-container"); root.append(table); clearElement(this.container); this.container.append(root)
	}
}

export const leaderboardWidget = widgetFactory("leaderboard", () => new LeaderboardWidget())
