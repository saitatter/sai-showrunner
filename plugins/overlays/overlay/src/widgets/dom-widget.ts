import {
	OverlayWidget,
	OverlayWidgetFactory,
	OverlayCommandMap,
	OverlayEventMap,
	WidgetContext,
	clearElement,
} from "showrunner-overlay-core"

export type OverlayConfigObject = Record<string, unknown>

export abstract class DomWidget<Config extends OverlayConfigObject = OverlayConfigObject> implements OverlayWidget<Config> {
	protected container!: HTMLElement
	protected config = {} as Config
	protected context!: WidgetContext

	mount(container: HTMLElement, config: Config, context: WidgetContext): void {
		this.container = container
		this.config = config ?? ({} as Config)
		this.context = context
		this.container.classList.add("showrunner-widget-root")
		this.onMount()
		this.render()
	}

	update(config: Config): void {
		this.config = config ?? ({} as Config)
		this.render()
	}

	destroy(): void {
		this.onDestroy()
		clearElement(this.container)
	}

	protected onMount(): void {}
	protected onDestroy(): void {}
	protected abstract render(): void

	protected listen<K extends keyof HTMLElementEventMap>(element: HTMLElement, type: K, handler: (event: HTMLElementEventMap[K]) => void): void {
		element.addEventListener(type, handler as EventListener)
		this.context.scope.add(() => element.removeEventListener(type, handler as EventListener))
	}

	protected onMessage<K extends keyof OverlayEventMap>(id: K, handler: (payload: OverlayEventMap[K]) => void): void {
		this.context.bridge.onEvent(id, handler)
	}

	protected onCommand<K extends keyof OverlayCommandMap>(id: K, handler: (args: OverlayCommandMap[K]["args"]) => OverlayCommandMap[K]["result"] | Promise<OverlayCommandMap[K]["result"]>): void {
		this.context.bridge.exposeCommand(id, handler)
	}
}

export function configWithDefaults<T extends OverlayConfigObject, D extends OverlayConfigObject>(config: T, defaults: D): T & D {
	return { ...defaults, ...(config ?? {}) } as T & D
}

export function positiveNumber(value: unknown, fallback: number): number {
	const number = Number(value)
	return Number.isFinite(number) && number > 0 ? number : fallback
}

export function widgetFactory<Config extends OverlayConfigObject>(id: string, create: () => OverlayWidget<Config>): OverlayWidgetFactory {
	return { id, create: () => create() as unknown as OverlayWidget<OverlayConfigObject> }
}
