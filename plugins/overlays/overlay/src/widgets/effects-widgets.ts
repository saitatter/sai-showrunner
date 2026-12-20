import {
	applyStyles,
	clearElement,
	createElement,
} from "showrunner-overlay-core"
import {
	resolveShaderUniformBindings,
	type ShaderUniformBindingMap,
	type ShaderUniformValue,
} from "showrunner-plugin-overlays-shared"
import { DomWidget, OverlayConfigObject, configWithDefaults, positiveNumber, widgetFactory } from "./dom-widget"
import { ShaderRenderer } from "./shader-renderer"

type ShaderPreset = "aurora" | "grid" | "plasma" | "nebula" | "scanlines" | "vortex" | "custom"

interface ShaderLayerConfig extends OverlayConfigObject {
	preset?: ShaderPreset
	customFragmentShader?: string
	accentColor?: string
	secondaryColor?: string
	intensity?: number
	speed?: number
	opacity?: number
	blendMode?: string
	text?: string
	shaderUniforms?: Record<string, ShaderUniformValue>
	shaderUniformBindings?: ShaderUniformBindingMap
}

interface EmoteRangeConfig {
	min?: number
	max?: number
}

interface EmoteSpamPreventionConfig {
	emoteRatio?: number
	emoteCapPerMessage?: number
	emoteCap?: number
}

interface EmoteLauncherConfig {
	x?: number
	y?: number
	angle?: number
	spread?: number
	velocity?: number | EmoteRangeConfig
}

interface EmoteBouncerConfig extends OverlayConfigObject {
	launchers?: readonly EmoteLauncherConfig[]
	emoteSize?: number | EmoteRangeConfig
	velocityMax?: number
	lifeTime?: number | EmoteRangeConfig
	gravityXScale?: number
	gravityYScale?: number
	shakeTime?: number
	shakeStrength?: number
	spamPrevention?: EmoteSpamPreventionConfig
}

const shaderPresets: Record<string, string> = {
	aurora: `precision mediump float;
uniform vec2 u_resolution; uniform float u_time; uniform vec3 u_accent; uniform vec3 u_secondary; uniform float u_intensity; uniform float u_speed;
void main() { vec2 uv = gl_FragCoord.xy / u_resolution.xy; float wave = sin((uv.x * 7.0 + u_time * u_speed) + sin(uv.y * 5.0 + u_time * 0.35)); float glow = smoothstep(0.15, 1.0, wave * 0.5 + 0.5) * u_intensity; vec3 color = mix(u_secondary, u_accent, uv.y + wave * 0.18); gl_FragColor = vec4(color, glow * 0.85); }`,
	grid: `precision mediump float;
uniform vec2 u_resolution; uniform float u_time; uniform vec3 u_accent; uniform vec3 u_secondary; uniform float u_intensity; uniform float u_speed;
void main() { vec2 uv = gl_FragCoord.xy / u_resolution.xy; vec2 grid = abs(fract((uv + vec2(u_time * 0.03 * u_speed, 0.0)) * 18.0) - 0.5); float lines = 1.0 - smoothstep(0.0, 0.035, min(grid.x, grid.y)); float pulse = 0.55 + 0.45 * sin(u_time * u_speed + uv.x * 4.0); vec3 color = mix(u_secondary, u_accent, pulse); gl_FragColor = vec4(color, lines * u_intensity); }`,
	plasma: `precision mediump float;
uniform vec2 u_resolution; uniform float u_time; uniform vec3 u_accent; uniform vec3 u_secondary; uniform float u_intensity; uniform float u_speed;
void main() { vec2 uv = (gl_FragCoord.xy * 2.0 - u_resolution.xy) / min(u_resolution.x, u_resolution.y); float value = sin(uv.x * 6.0 + u_time * u_speed) + sin(uv.y * 5.0 - u_time * 0.7 * u_speed) + sin((uv.x + uv.y) * 4.0 + u_time * 0.5 * u_speed); value = value / 3.0 * 0.5 + 0.5; vec3 color = mix(u_secondary, u_accent, value); gl_FragColor = vec4(color, value * u_intensity); }`,
	nebula: `precision mediump float;
uniform vec2 u_resolution; uniform float u_time; uniform vec3 u_accent; uniform vec3 u_secondary; uniform float u_intensity; uniform float u_speed;
float field(vec2 p) { float value = 0.0; float scale = 1.0; for (int i = 0; i < 4; i++) { value += abs(sin(p.x * scale + u_time * 0.15 * u_speed) + cos(p.y * scale - u_time * 0.2 * u_speed)) / scale; p = mat2(0.8, -0.6, 0.6, 0.8) * p * 1.35; scale *= 1.7; } return value; }
void main() { vec2 uv = (gl_FragCoord.xy * 2.0 - u_resolution.xy) / min(u_resolution.x, u_resolution.y); float cloud = smoothstep(0.9, 2.4, field(uv * 1.4)); vec3 color = mix(u_secondary * 0.35, u_accent, cloud); gl_FragColor = vec4(color, cloud * u_intensity * 0.78); }`,
	scanlines: `precision mediump float;
uniform vec2 u_resolution; uniform float u_time; uniform vec3 u_accent; uniform vec3 u_secondary; uniform float u_intensity; uniform float u_speed;
void main() { vec2 uv = gl_FragCoord.xy / u_resolution.xy; float line = smoothstep(0.48, 0.5, sin((uv.y + u_time * 0.04 * u_speed) * 220.0) * 0.5 + 0.5); float sweep = smoothstep(0.02, 0.0, abs(fract(uv.y + u_time * 0.08 * u_speed) - 0.5)); float edge = smoothstep(0.0, 0.35, uv.x) * smoothstep(1.0, 0.65, uv.x); vec3 color = mix(u_secondary, u_accent, uv.x + sweep * 0.4); gl_FragColor = vec4(color, (line * 0.2 + sweep * 0.8) * edge * u_intensity); }`,
	vortex: `precision mediump float;
uniform vec2 u_resolution; uniform float u_time; uniform vec3 u_accent; uniform vec3 u_secondary; uniform float u_intensity; uniform float u_speed;
void main() { vec2 uv = (gl_FragCoord.xy * 2.0 - u_resolution.xy) / min(u_resolution.x, u_resolution.y); float radius = length(uv); float angle = atan(uv.y, uv.x); float swirl = sin(angle * 5.0 + radius * 11.0 - u_time * u_speed * 1.4); float ring = smoothstep(0.45, 0.02, abs(swirl * 0.08 + radius - 0.52)); vec3 color = mix(u_secondary, u_accent, swirl * 0.5 + 0.5); gl_FragColor = vec4(color, ring * (1.0 - smoothstep(0.2, 1.05, radius)) * u_intensity); }`,
}

class ShaderLayerWidget extends DomWidget<ShaderLayerConfig> {
	private canvas?: HTMLCanvasElement
	private renderer?: ShaderRenderer
	private error = ""
	private acquiredBindingStates = new Set<string>()

	protected onMount(): void {
		this.render()
	}

	protected onDestroy(): void {
		this.renderer?.dispose()
		this.renderer = undefined
		for (const key of this.acquiredBindingStates) {
			const [plugin, state] = key.split(":")
			if (plugin && state) this.context.bridge.releaseState(plugin, state)
		}
		this.acquiredBindingStates.clear()
	}

	protected render(): void {
		this.renderer?.dispose(); this.renderer = undefined
		const config = configWithDefaults(this.config, { preset: "aurora", customFragmentShader: "", accentColor: "#9146ff", secondaryColor: "#00d1ff", intensity: 0.8, speed: 1, opacity: 1, blendMode: "normal", text: "", shaderUniforms: {} as Record<string, ShaderUniformValue>, shaderUniformBindings: {} as ShaderUniformBindingMap })
		this.syncBindingStates(config.shaderUniformBindings ?? {})
		const root = createElement("div", "shader-layer"); applyStyles(root, { opacity: config.opacity, mixBlendMode: config.blendMode })
		this.canvas = createElement("canvas", "shader-layer__canvas")
		root.append(this.canvas)
		if (config.text) { const text = createElement("div", "shader-layer__text"); text.textContent = config.text; root.append(text) }
		clearElement(this.container); this.container.append(root)
		try {
			this.error = ""
			this.renderer = new ShaderRenderer({ canvas: this.canvas, onError: (message) => { this.error = message; const fallback = createElement("div", "shader-layer__fallback"); fallback.textContent = `Shader unavailable: ${message}`; root.append(fallback) }, fragmentSource: this.shaderSource(config), getAccentColor: () => hexToVec3(config.accentColor, [0.57, 0.27, 1]), getSecondaryColor: () => hexToVec3(config.secondaryColor, [0, 0.82, 1]), getIntensity: () => Number(config.intensity ?? 0.8), getSpeed: () => Number(config.speed ?? 1), getCustomUniforms: () => resolveShaderUniformBindings(config.shaderUniforms ?? {}, config.shaderUniformBindings ?? {}, { config, states: this.stateSnapshot(config.shaderUniformBindings ?? {}) }) })
		} catch (error) { this.error = error instanceof Error ? error.message : String(error); const fallback = createElement("div", "shader-layer__fallback"); fallback.textContent = `Shader unavailable: ${this.error}`; root.append(fallback) }
	}

	private shaderSource(config: ShaderLayerConfig): string {
		const customFragmentShader = config.customFragmentShader
		if (config.preset === "custom" && customFragmentShader && customFragmentShader.trim()) return customFragmentShader
		return shaderPresets[config.preset ?? "aurora"] ?? shaderPresets.aurora
	}

	private syncBindingStates(bindings: ShaderUniformBindingMap): void {
		const next = new Set(Object.values(bindings).filter((binding) => binding.source === "state").map((binding) => `${binding.plugin}:${binding.state}`))
		for (const key of this.acquiredBindingStates) {
			if (next.has(key)) continue
			const [plugin, state] = key.split(":")
			if (plugin && state) this.context.bridge.releaseState(plugin, state)
		}
		for (const key of next) {
			if (this.acquiredBindingStates.has(key)) continue
			const [plugin, state] = key.split(":")
			if (plugin && state) this.context.bridge.acquireState(plugin, state)
		}
		this.acquiredBindingStates = next
	}

	private stateSnapshot(bindings: ShaderUniformBindingMap): Record<string, Record<string, unknown>> {
		const states: Record<string, Record<string, unknown>> = {}
		for (const binding of Object.values(bindings)) {
			if (binding.source !== "state") continue
			states[binding.plugin] ??= {}
			states[binding.plugin][binding.state] = this.context.state.get(binding.plugin, binding.state)
		}
		return states
	}
}

function hexToVec3(hex: string, fallback: [number, number, number]): [number, number, number] {
	const match = String(hex || "").match(/^#?([0-9a-f]{3}|[0-9a-f]{6})$/i)
	if (!match) return fallback
	let value = match[1]; if (value.length === 3) value = value.split("").map((part) => part + part).join("")
	const parsed = Number.parseInt(value, 16)
	return [((parsed >> 16) & 255) / 255, ((parsed >> 8) & 255) / 255, (parsed & 255) / 255]
}

export const shaderLayerWidget = widgetFactory("shaderLayer", () => new ShaderLayerWidget())

interface BouncingEmote {
	id: string
	image: HTMLImageElement
	x: number
	y: number
	vx: number
	vy: number
	angle: number
	angularVelocity: number
	width: number
	height: number
	expiresAt: number
}

class EmoteBouncerWidget extends DomWidget<EmoteBouncerConfig> {
	private root?: HTMLElement
	private readonly emotes = new Map<string, BouncingEmote>()
	private counter = 0
	private frame?: number
	private lastTimestamp?: number
	private nextShakeAt = 0

	protected onMount(): void {
		this.onMessage("twitch_message", (message) => this.spawnFromMessage(message))
		this.onCommand("spawnEmotes", (args) => {
			const values = args as unknown[]
			this.spawnFromMessage(values.length === 1 ? values[0] : values)
			return undefined
		})
		this.root = createElement("div", "bounce-house")
		this.container.append(this.root)
		this.renderLaunchers()
		if (!this.context.isEditor) this.frame = requestAnimationFrame((timestamp) => this.tick(timestamp))
	}

	protected onDestroy(): void {
		if (this.frame !== undefined) cancelAnimationFrame(this.frame)
		this.frame = undefined
		this.emotes.clear()
	}

	protected render(): void {
		if (!this.root) return
		this.renderLaunchers()
		for (const emote of this.emotes.values()) this.updateImage(emote)
	}

	private renderLaunchers(): void {
		if (!this.root) return
		for (const marker of [...this.root.querySelectorAll(".launch-indicator")]) marker.remove()
		if (!this.context.isEditor) return
		for (const launcher of this.config.launchers ?? []) {
			const marker = createElement("span", "launch-indicator")
			applyStyles(marker, { left: `${Number(launcher.x) || 0}px`, top: `${Number(launcher.y) || 0}px` })
			const cone = createElement("span", "launch-cone")
			const width = positiveRange(launcher.velocity, 1) * 400
			const height = width * Math.sin((Number(launcher.spread ?? 20) * Math.PI) / 360) * 2
			applyStyles(cone, {
				width: `${width}px`,
				height: `${height}px`,
				left: "50%",
				top: `calc(50% - ${height / 2}px)`,
				transform: `rotate(${Number(launcher.angle) || 0}deg)`,
			})
			marker.append(cone)
			this.root.append(marker)
		}
	}

	private spawnFromMessage(message: unknown): void {
		const messageRecord = asRecord(message)
		const chunks: unknown[] = Array.isArray(message)
			? message
			: Array.isArray(messageRecord?.emotes)
				? messageRecord.emotes
				: []
		const emotes = chunks
			.map((chunk) => {
				const record = asRecord(chunk)
				return record?.type === "emote" ? record.emote : chunk
			})
			.map(asRecord)
			.filter((emote): emote is Record<string, unknown> => Boolean(emote?.urls || emote?.url))
		const ratio = Math.max(0, Math.ceil(Number(this.config.spamPrevention?.emoteRatio ?? 1)))
		const capPerMessage = Number(this.config.spamPrevention?.emoteCapPerMessage)
		let spawned = 0
		for (let repeat = 0; repeat < ratio; repeat++) {
			for (const emote of emotes) {
				if (Number.isFinite(capPerMessage) && capPerMessage > 0 && spawned >= capPerMessage) return
				if (this.spawnEmote(emote)) spawned++
			}
		}
	}

	private spawnEmote(emote: Record<string, unknown>): boolean {
		const urls = asRecord(emote.urls)
		const imageUrl = urls?.url4x ?? urls?.url3x ?? urls?.url2x ?? urls?.url1x ?? emote.url
		if (typeof imageUrl !== "string" || !imageUrl) return false
		const size = randomRange(this.config.emoteSize, 80)
		const aspectRatio = positiveNumber(emote?.aspectRatio, 1)
		const width = size / aspectRatio
		const launcher = Array.isArray(this.config.launchers) && this.config.launchers.length
			? this.config.launchers[Math.floor(Math.random() * this.config.launchers.length)]
			: undefined
		const angle = launcher ? Number(launcher.angle) + (Math.random() - 0.5) * Number(launcher.spread ?? 20) : 0
		const velocity = launcher ? randomRange(launcher.velocity, 0.4) : (Math.random() - 0.5) * Number(this.config.velocityMax ?? 0.4)
		const radians = (angle * Math.PI) / 180
		const body: BouncingEmote = {
			id: `emote-${this.counter++}`,
			image: createElement("img", "bouncey-body"),
			x: launcher ? Number(launcher.x) || 0 : Math.random() * this.container.clientWidth,
			y: launcher ? Number(launcher.y) || 0 : Math.random() * this.container.clientHeight,
			vx: launcher ? Math.cos(radians) * velocity * 0.5 : velocity,
			vy: launcher ? Math.sin(radians) * velocity * 0.5 : (Math.random() - 0.5) * Number(this.config.velocityMax ?? 0.4),
			angle: 0,
			angularVelocity: 0,
			width,
			height: size,
			expiresAt: performance.now() + randomRange(this.config.lifeTime, 7) * 1000,
		}
		body.image.src = imageUrl
		body.image.draggable = false
		body.image.width = width
		body.image.height = size
		this.enforceCap()
		this.emotes.set(body.id, body)
		this.root?.append(body.image)
		this.updateImage(body)
		return true
	}

	private enforceCap(): void {
		const cap = Number(this.config.spamPrevention?.emoteCap)
		if (!Number.isFinite(cap) || cap < 1) return
		while (this.emotes.size >= cap) {
			const first = this.emotes.keys().next().value as string | undefined
			if (!first) break
			this.removeEmote(first)
		}
	}

	private removeEmote(id: string): void {
		const emote = this.emotes.get(id)
		if (!emote) return
		emote.image.remove()
		this.emotes.delete(id)
	}

	private tick(timestamp: number): void {
		const delta = this.lastTimestamp === undefined ? 0 : Math.min(0.05, Math.max(0, timestamp - this.lastTimestamp) / 1000)
		this.lastTimestamp = timestamp
		const width = Math.max(1, this.container.clientWidth)
		const height = Math.max(1, this.container.clientHeight)
		const gravityX = Number(this.config.gravityXScale ?? 0) * 35
		const gravityY = Number(this.config.gravityYScale ?? 1) * 35
		for (const [id, emote] of this.emotes) {
			if (timestamp >= emote.expiresAt) { this.removeEmote(id); continue }
			emote.vx += gravityX * delta
			emote.vy += gravityY * delta
			emote.x += emote.vx * 60 * delta
			emote.y += emote.vy * 60 * delta
			emote.angle += emote.angularVelocity * delta
			const radiusX = emote.width / 2
			const radiusY = emote.height / 2
			if (emote.x < radiusX || emote.x > width - radiusX) { emote.x = Math.max(radiusX, Math.min(width - radiusX, emote.x)); emote.vx *= -0.8 }
			if (emote.y < radiusY || emote.y > height - radiusY) { emote.y = Math.max(radiusY, Math.min(height - radiusY, emote.y)); emote.vy *= -0.8 }
			this.updateImage(emote)
		}
		const shakeTime = Number(this.config.shakeTime ?? 5)
		if (shakeTime > 0 && timestamp >= this.nextShakeAt) {
			this.nextShakeAt = timestamp + shakeTime * 1000
			const strength = Number(this.config.shakeStrength ?? 1) * 0.08
			for (const emote of this.emotes.values()) { emote.vx += (Math.random() - 0.5) * strength; emote.vy -= Math.random() * strength }
		}
		this.frame = requestAnimationFrame((next) => this.tick(next))
	}

	private updateImage(emote: BouncingEmote): void {
		applyStyles(emote.image, { left: `${emote.x}px`, top: `${emote.y}px`, transform: `translate(-50%, -50%) rotate(${emote.angle}rad)` })
	}
}

function asRecord(value: unknown): Record<string, unknown> | undefined {
	return value !== null && typeof value === "object" && !Array.isArray(value)
		? value as Record<string, unknown>
		: undefined
}

function randomRange(value: unknown, fallback: number): number {
	if (typeof value === "number" && Number.isFinite(value)) return value
	const range = asRecord(value)
	const min = Number(range?.min)
	const max = Number(range?.max ?? min)
	if (!Number.isFinite(min)) return fallback
	return min + Math.random() * Math.max(0, (Number.isFinite(max) ? max : min) - min)
}

function positiveRange(value: unknown, fallback: number): number {
	return Math.max(0, randomRange(value, fallback))
}

export const emoteBouncerWidget = widgetFactory("emote-bounce", () => new EmoteBouncerWidget())
