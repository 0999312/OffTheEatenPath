extends Control
## 全屏纸纹：一层极淡的颗粒盖在所有东西上面，让界面像「印在同一张纸上」，
## 而不是几块各自干净的矢量色块拼起来的。
##
## 为什么画在最上层而不是背景里：纸纹的意义是统一材质。只画在背景上，
## 纸片、按钮、文字各自是干净的，反而更露馅。
##
## 2026-11-09：改成预生成一张可平铺的颗粒纹理，`_draw()` 只画一次。
## 旧实现每帧画 2400 个 `draw_circle`，Web/移动端每帧都在提交几千条绘制命令，
## 是 HTML5 卡顿的主要来源之一。粒子数量与种子不变，观感按纹理平铺还原。

## 颗粒数量：少了看不出，多了会糊成噪点电视
const GRAIN_COUNT := 2400
const GRAIN_SEED := 880301
## 颗粒半径范围（纹理空间；1024 边长下约等于屏幕上的 1–2 px）
const GRAIN_RADIUS := Vector2(0.5, 1.5)
## 颗粒颜色：墨色，透明度极低
const GRAIN_TINT := Color(0.11, 0.16, 0.21, 0.055)
## 纹理边长：1024 在 1280×720 下几乎 1:1 平铺，再小颗粒会被拉伸
const TEXTURE_SIZE := 1024

var _texture: Texture2D


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texture = _build_texture()


## 一次性把颗粒画进纹理；之后每帧只提交一次纹理绘制。
func _build_texture() -> Texture2D:
	var img := Image.create_empty(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(GRAIN_TINT.r, GRAIN_TINT.g, GRAIN_TINT.b, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = GRAIN_SEED
	for index in GRAIN_COUNT:
		var center := Vector2i(
				int(rng.randf() * float(TEXTURE_SIZE)),
				int(rng.randf() * float(TEXTURE_SIZE)))
		var radius := rng.randf_range(GRAIN_RADIUS.x, GRAIN_RADIUS.y)
		_stamp(img, center, radius)
	return ImageTexture.create_from_image(img)


## 在纹理上盖一个软边圆点：中心最实，边缘淡出，避免硬像素块。
func _stamp(img: Image, center: Vector2i, radius: float) -> void:
	var limit := maxf(radius, 1.0)
	var span := ceili(limit)
	for offset_y in range(-span, span + 1):
		for offset_x in range(-span, span + 1):
			var distance := Vector2(float(offset_x), float(offset_y)).length()
			if distance > limit:
				continue
			var px := center + Vector2i(offset_x, offset_y)
			if px.x < 0 or px.y < 0 or px.x >= TEXTURE_SIZE or px.y >= TEXTURE_SIZE:
				continue
			var alpha := GRAIN_TINT.a * (1.0 - distance / (limit + 0.001))
			img.set_pixel(px.x, px.y, Color(GRAIN_TINT.r, GRAIN_TINT.g, GRAIN_TINT.b, alpha))


func _draw() -> void:
	if _texture != null:
		draw_texture_rect(_texture, Rect2(Vector2.ZERO, size), true)
