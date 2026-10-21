class_name UiTheme
## 메뉴 공통 모양: 귀엽고 따뜻하게 — 크림색 둥근 버튼, 여우 주황 테두리, 마우스를 올리면 분홍빛으로 통통.
## 타이틀·일시정지·설정 창이 모두 이 테마를 쓴다.

const CREAM := Color("fff4e3")
const CREAM_HOVER := Color("ffe3cc")
const CREAM_PRESS := Color("ffd2b0")
const ORANGE := Color("f28c38")
const CORAL := Color("ff6f7d")
const PLUM := Color("5b3a52")
const PLUM_SOFT := Color("8a6a80")
const NIGHT := Color("231b3a")
const PANEL := Color("fff8ee")


static func _box(bg: Color, border: Color, border_w: int = 3, radius: int = 18, shadow: int = 4) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_w)
	box.set_corner_radius_all(radius)
	box.shadow_color = Color(0.1, 0.05, 0.15, 0.35)
	box.shadow_size = shadow
	box.shadow_offset = Vector2(0, 3)
	box.content_margin_left = 22
	box.content_margin_right = 22
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	box.anti_aliasing = true
	return box


static func make() -> Theme:
	var t := Theme.new()
	t.default_font_size = 24
	# 버튼
	t.set_stylebox("normal", "Button", _box(CREAM, ORANGE))
	t.set_stylebox("hover", "Button", _box(CREAM_HOVER, CORAL))
	t.set_stylebox("pressed", "Button", _box(CREAM_PRESS, CORAL))
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), CORAL, 4, 18, 0))
	t.set_stylebox("disabled", "Button", _box(Color(0.92, 0.88, 0.86, 0.7), Color(0.75, 0.68, 0.7), 3, 18, 0))
	t.set_color("font_color", "Button", PLUM)
	t.set_color("font_hover_color", "Button", Color("c2405a"))
	t.set_color("font_focus_color", "Button", Color("c2405a"))
	t.set_color("font_pressed_color", "Button", Color("a8304a"))
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.48, 0.52))
	t.set_font_size("font_size", "Button", 26)
	# 창 (설정·일시정지)
	var panel := _box(PANEL, ORANGE, 4, 26, 10)
	panel.content_margin_left = 34
	panel.content_margin_right = 34
	panel.content_margin_top = 26
	panel.content_margin_bottom = 26
	t.set_stylebox("panel", "PanelContainer", panel)
	# 글자
	t.set_color("font_color", "Label", PLUM)
	t.set_font_size("font_size", "Label", 22)
	# 미끄럼 막대: 크림색 홈에 주황으로 차오름
	var track := _box(Color("f3dcc4"), Color("e7b98f"), 2, 8, 0)
	track.content_margin_top = 5
	track.content_margin_bottom = 5
	t.set_stylebox("slider", "HSlider", track)
	var fill := _box(ORANGE, Color("e0762a"), 2, 8, 0)
	fill.content_margin_top = 5
	fill.content_margin_bottom = 5
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", _dot_icon(ORANGE, CREAM))
	t.set_icon("grabber_highlight", "HSlider", _dot_icon(CORAL, CREAM))
	# 켜고 끄기
	t.set_color("font_color", "CheckButton", PLUM)
	t.set_color("font_hover_color", "CheckButton", Color("c2405a"))
	t.set_color("font_focus_color", "CheckButton", Color("c2405a"))
	t.set_font_size("font_size", "CheckButton", 22)
	t.set_stylebox("focus", "CheckButton", _box(Color(0, 0, 0, 0), CORAL, 3, 14, 0))
	t.set_stylebox("focus", "HSlider", _box(Color(0, 0, 0, 0), CORAL, 2, 10, 0))
	return t


## 동그란 손잡이 (가운데 크림색 점)
static func _dot_icon(ring: Color, center: Color) -> ImageTexture:
	var size := 26
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			var a := clampf(size * 0.5 - d, 0.0, 1.0)
			if a <= 0.0:
				continue
			var col := ring if d > 6.0 else center
			img.set_pixel(x, y, Color(col, a))
	return ImageTexture.create_from_image(img)


## 버튼에 귀여운 움직임: 마우스를 올리면 살짝 커지고(통통), 누르면 결정 소리
static func bounce(button: Button) -> void:
	button.pivot_offset = button.size * 0.5
	button.resized.connect(func() -> void: button.pivot_offset = button.size * 0.5)
	var grow := func(on: bool) -> void:
		if not button.is_inside_tree():
			return
		var tw := button.create_tween()
		tw.tween_property(button, "scale", Vector2.ONE * (1.06 if on else 1.0), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	button.mouse_entered.connect(func() -> void:
		grow.call(true)
		if not button.disabled:
			Audio.play(&"ui_move"))
	button.mouse_exited.connect(func() -> void: grow.call(false))
	button.focus_entered.connect(func() -> void:
		grow.call(true)
		Audio.play(&"ui_move"))
	button.focus_exited.connect(func() -> void: grow.call(false))
