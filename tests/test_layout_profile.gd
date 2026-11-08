extends GutTest
## 屏幕档位：判定、画布、字号倍率与竖屏矩形表。
## 2026-11-09 用户拍板取消中宽档：横屏（含横屏手机、4:3 小窗）统一走 WIDE，
## 只按 1280×720 等比缩放。这些数字是手机实测后定下的
## （见 docs/design/2026-11-09-responsive-ui-and-mobile-perf.md），改动即改设计。


func test_portrait_is_narrow() -> void:
	assert_eq(LayoutProfile.kind_for(Vector2(390, 844)), LayoutProfile.Kind.NARROW, "390×844 竖屏应归窄档")
	assert_eq(LayoutProfile.kind_for(Vector2(1080, 2400)), LayoutProfile.Kind.NARROW, "1080×2400 竖屏应归窄档")
	assert_eq(LayoutProfile.kind_for(Vector2(900, 1000)), LayoutProfile.Kind.NARROW, "接近方形但更高，仍算竖屏")


func test_horizontal_is_wide() -> void:
	# 中宽档已取消：横屏手机、4:3 小窗都按 1280×720 等比缩放
	assert_eq(LayoutProfile.kind_for(Vector2(844, 390)), LayoutProfile.Kind.WIDE, "844×390 横屏手机归宽档")
	assert_eq(LayoutProfile.kind_for(Vector2(1024, 768)), LayoutProfile.Kind.WIDE, "1024×768 小窗归宽档")
	assert_eq(LayoutProfile.kind_for(Vector2(600, 600)), LayoutProfile.Kind.WIDE, "方屏不算竖屏，归宽档")
	assert_eq(LayoutProfile.kind_for(Vector2(1280, 720)), LayoutProfile.Kind.WIDE, "1280×720 仍是宽档")
	assert_eq(LayoutProfile.kind_for(Vector2(1920, 1080)), LayoutProfile.Kind.WIDE, "1920×1080 仍是宽档")
	assert_eq(LayoutProfile.kind_for(Vector2.ZERO), LayoutProfile.Kind.WIDE, "拿不到尺寸时不要贸然切窄档")


func test_canvas_per_kind() -> void:
	assert_eq(LayoutProfile.canvas_for(LayoutProfile.Kind.WIDE), Vector2i(1280, 720))
	assert_eq(LayoutProfile.canvas_for(LayoutProfile.Kind.NARROW), Vector2i(540, 1168))


func test_font_scale_only_grows_on_narrow() -> void:
	assert_almost_eq(LayoutProfile.font_scale_for(LayoutProfile.Kind.NARROW), 1.1, 0.001)
	assert_almost_eq(LayoutProfile.font_scale_for(LayoutProfile.Kind.WIDE), 1.0, 0.001)
	assert_true(LayoutProfile.is_compact(LayoutProfile.Kind.NARROW))
	assert_false(LayoutProfile.is_compact(LayoutProfile.Kind.WIDE))


func test_narrow_layout_rects() -> void:
	var view := Vector2(540, 1168)
	var rects := LayoutProfile.layout_for(LayoutProfile.Kind.NARROW, view)
	assert_eq(rects["columns"], 3, "竖屏入口三列两行，少占一行高度")
	assert_eq(rects["hud"] as Rect2, Rect2(20, 24, 500, 132))
	assert_eq(rects["table"] as Rect2, Rect2(20, 168, 500, 532))
	assert_eq(rects["grid"] as Rect2, Rect2(20, 714, 500, 250))
	assert_eq(rects["card"] as Vector2, Vector2(160, 120), "三列卡宽 =(500-20)/3，留 10 的列距")
	assert_eq(rects["tutorial"] as Rect2, Rect2(20, 642, 500, 58), "教程贴桌面底部仓库按钮那一行")
	assert_almost_eq(float(rects["harvest_band"]), 184.0, 0.001)


func test_wide_has_no_rect_table() -> void:
	assert_true(LayoutProfile.layout_for(LayoutProfile.Kind.WIDE, Vector2(1280, 720)).is_empty(), "宽档走房间居中老逻辑")


func test_hotspot_look_matches_layout() -> void:
	for kind in [LayoutProfile.Kind.WIDE, LayoutProfile.Kind.NARROW]:
		var look := LayoutProfile.hotspot_look(kind)
		var rects := LayoutProfile.layout_for(kind, Vector2(540, 1168))
		if kind == LayoutProfile.Kind.WIDE:
			continue
		assert_eq(look["size"] as Vector2, rects["card"] as Vector2, "入口卡尺寸应与矩形表一致")


func test_apply_window_writes_canvas_size() -> void:
	var window := Window.new()
	add_child_autofree(window)
	LayoutProfile.apply_window(window, LayoutProfile.Kind.NARROW)
	assert_eq(window.content_scale_size, Vector2i(540, 1168))
	assert_eq(window.content_scale_mode, Window.CONTENT_SCALE_MODE_CANVAS_ITEMS)
	assert_eq(window.content_scale_aspect, Window.CONTENT_SCALE_ASPECT_EXPAND)
