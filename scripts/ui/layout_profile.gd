class_name LayoutProfile
extends RefCounted
## 屏幕档位：把「窗口有多宽」翻译成两套排版，而不是把 1280×720 的桌面硬缩到所有屏幕上。
##
## 为什么要分档：canvas_items + expand 只会等比缩放，竖屏 390 宽时设计稿被压到 0.305 倍，
## 正文 19 设计像素只剩 5.8 物理像素（2026-11-09 手机实测），所以竖屏必须换一套画布尺寸，
## 让设计单位重新变得「够大」；横屏手机则介于两者之间。
##
## 两种档位（画布尺寸是 content_scale_size，不是窗口像素）：
## - WIDE   1280×720：桌面/横屏布局，房间固定 1280×720 居中；
## - NARROW 540×1168：竖屏手机，HUD 两行、桌面在上、入口 3 列 2 行、采集带 2 列。
##
## 2026-11-09 用户拍板：取消中宽档。横屏（含横屏手机、4:3 小窗）统一走 WIDE，
## 只按 1280×720 等比缩放；介于两者之间的「中宽」排版在真实窗口里不美观，不再维护。
##
## 这里只放「判定与常量」，不碰节点：main.gd 负责把矩形套到具体控件上，
## 各层（HUD / 采集带 / 面板 / 引导条）各自按档位重建自己的内部结构。

enum Kind {
	WIDE,
	NARROW,
}

## 设计画布（content_scale_size）。WIDE 与项目默认设置一致。
const CANVAS_WIDE := Vector2i(1280, 720)
const CANVAS_NARROW := Vector2i(540, 1168)

## 竖屏判定：高至少是宽的 1.10 倍。留 10% 余量，免得方屏被当成竖屏。
const PORTRAIT_RATIO := 1.10

## 窄档统一 1.1 倍字号：19→21，标题 30→33。再大 HUD 四张卡就排不下一行。
const NARROW_FONT_SCALE := 1.1

## 当前档位。面板、采集带这类「打开时才知道自己在哪」的组件读它。
static var current_kind: Kind = Kind.WIDE


## 探测「物理/CSS 像素」尺寸，用于判定档位。
## Web 必须用 window.innerWidth/Height：DevicePixelRatio 会把 390×844 报成 1170×2532。
static func detect_size() -> Vector2:
	var web_size := _web_size()
	if web_size.x > 0.0 and web_size.y > 0.0:
		return web_size
	var window_size := Vector2(DisplayServer.window_get_size())
	if window_size.x <= 0.0 or window_size.y <= 0.0:
		return Vector2.ZERO
	# 桌面高 DPI：window_get_size 是物理像素，screen_get_scale 是系统缩放。
	var scale := 1.0
	if DisplayServer.has_method("screen_get_scale"):
		scale = maxf(1.0, DisplayServer.screen_get_scale())
	return window_size / scale


## Web 上 JavaScriptBridge 是引擎单例；拿不到就退回 DisplayServer（老版本/非 Web）。
static func _web_size() -> Vector2:
	if not Engine.has_singleton("JavaScriptBridge"):
		return Vector2.ZERO
	var bridge := Engine.get_singleton("JavaScriptBridge")
	if bridge == null:
		return Vector2.ZERO
	# 桌面构建里这个单例也可能存在（拿不到值会返回 null），所以先验类型再转数。
	var raw_width: Variant = bridge.call("eval", "window.innerWidth || 0")
	var raw_height: Variant = bridge.call("eval", "window.innerHeight || 0")
	if typeof(raw_width) != TYPE_FLOAT and typeof(raw_width) != TYPE_INT:
		return Vector2.ZERO
	if typeof(raw_height) != TYPE_FLOAT and typeof(raw_height) != TYPE_INT:
		return Vector2.ZERO
	var width := float(raw_width)
	var height := float(raw_height)
	if width <= 0.0 or height <= 0.0:
		return Vector2.ZERO
	return Vector2(width, height)


static func kind_for(physical: Vector2) -> Kind:
	if physical.x <= 0.0 or physical.y <= 0.0:
		return Kind.WIDE
	if physical.y >= physical.x * PORTRAIT_RATIO:
		return Kind.NARROW
	return Kind.WIDE


static func canvas_for(kind: Kind) -> Vector2i:
	match kind:
		Kind.NARROW:
			return CANVAS_NARROW
		_:
			return CANVAS_WIDE


static func font_scale_for(kind: Kind) -> float:
	return NARROW_FONT_SCALE if kind == Kind.NARROW else 1.0


static func is_compact(kind: Kind) -> bool:
	return kind != Kind.WIDE


## 把档位写进 Window。canvas_items + expand 是项目既有组合，这里只换画布尺寸。
static func apply_window(window: Window, kind: Kind) -> void:
	if window == null:
		return
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	window.content_scale_size = canvas_for(kind)


## 紧凑档的矩形表（坐标相对房间/视口左上角，单位是设计像素）。
## WIDE 不走这张表：它保持「1280×720 房间居中」的老逻辑，免得动到已验收的桌面布局。
static func layout_for(kind: Kind, view: Vector2) -> Dictionary:
	match kind:
		Kind.NARROW:
			var width := maxf(view.x - 40.0, 320.0)
			var card_width := floorf((width - 20.0) / 3.0)
			return {
				"hud": Rect2(20.0, 24.0, width, 132.0),
				"table": Rect2(20.0, 168.0, width, 532.0),
				"grid": Rect2(20.0, 714.0, width, 250.0),
				# 教程贴桌面底部「看看仓库」那一行，58 高只留标题 + 按钮
				"tutorial": Rect2(20.0, 642.0, width, 58.0),
				"columns": 3,
				"card": Vector2(card_width, 120.0),
				"harvest_band": 184.0,
			}
		_:
			return {}


## 入口卡在紧凑档里的尺寸与字号（hotspot_card.apply_layout 的参数）。
static func hotspot_look(kind: Kind) -> Dictionary:
	match kind:
		Kind.NARROW:
			return {
				"size": Vector2(160.0, 120.0),
				"icon_box": 40.0,
				"icon": 32.0,
				"title": 18,
				"subtitle": 12,
				"show_subtitle": true,
				"subtitle_wrap": false,
			}
		_:
			return {
				"size": Vector2(186.0, 145.0),
				"icon_box": 56.0,
				"icon": 34.0,
				"title": 21,
				"subtitle": 14,
				"show_subtitle": true,
			}
