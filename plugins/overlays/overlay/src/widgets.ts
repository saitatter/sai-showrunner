import type { OverlayWidgetFactory } from "showrunner-overlay-core"
import { barWidget, labelWidget, leaderboardWidget, sceneBannerWidget } from "./widgets/basic-widgets"
import { emoteBouncerWidget, shaderLayerWidget } from "./widgets/effects-widgets"
import { alertWidget, chatFeedWidget, paidAlertWidget } from "./widgets/feed-and-alerts"

export {
	alertWidget,
	barWidget,
	chatFeedWidget,
	emoteBouncerWidget,
	labelWidget,
	leaderboardWidget,
	paidAlertWidget,
	sceneBannerWidget,
	shaderLayerWidget,
}

export const overlayWidgetFactories: readonly OverlayWidgetFactory[] = [
	alertWidget,
	barWidget,
	chatFeedWidget,
	emoteBouncerWidget,
	labelWidget,
	leaderboardWidget,
	paidAlertWidget,
	sceneBannerWidget,
	shaderLayerWidget,
]
