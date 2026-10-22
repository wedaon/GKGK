class_name SettingsPanel
extends PanelContainer
## 설정 창 (타이틀·일시정지 메뉴가 같이 씀): 소리 크기 셋, 전체 화면, 화면 흔들림. 바꾸면 바로 적용·저장된다.
## 닫기를 누르면 closed 신호.

signal closed

var _close: Button
var _first: Control


func _ready() -> void:
	theme = UiTheme.make()
	custom_minimum_size = Vector2(560, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	var title := Label.new()
	title.text = "설정"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", UiTheme.ORANGE)
	box.add_child(title)
	if Audio.MUTED:
		var muted := Label.new()
		muted.text = "소리는 지금 잠시 꺼 두었어요"
		muted.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		muted.add_theme_font_size_override("font_size", 18)
		muted.add_theme_color_override("font_color", UiTheme.CORAL)
		box.add_child(muted)
	_first = _slider_row(box, "전체 소리", &"master_volume")
	_slider_row(box, "배경음악", &"music_volume")
	_slider_row(box, "효과음", &"sfx_volume")
	_slider_row(box, "화면 흔들림", &"screen_shake")
	var full := CheckButton.new()
	full.text = "전체 화면"
	full.button_pressed = Settings.fullscreen
	full.toggled.connect(func(on: bool) -> void:
		Settings.set_value(&"fullscreen", on)
		Audio.play(&"ui_confirm"))
	box.add_child(full)
	var keys := Label.new()
	keys.text = "이동 A·D   점프 Space   조준 마우스   쏘기 왼쪽 클릭\n다시 시작 R   잠시 멈춤 Esc"
	keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	keys.add_theme_font_size_override("font_size", 18)
	keys.add_theme_color_override("font_color", UiTheme.PLUM_SOFT)
	box.add_child(keys)
	_close = Button.new()
	_close.text = "닫기"
	_close.custom_minimum_size = Vector2(200, 52)
	_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close.pressed.connect(close)
	UiTheme.bounce(_close)
	box.add_child(_close)


## 이름 · 미끄럼 막대 · 퍼센트 한 줄
func _slider_row(box: VBoxContainer, label_text: String, key: StringName) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(150, 0)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 5
	slider.value = roundf(float(Settings.get(key)) * 100.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(220, 26)
	row.add_child(slider)
	var value := Label.new()
	value.text = "%d%%" % slider.value
	value.custom_minimum_size = Vector2(70, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	slider.value_changed.connect(func(v: float) -> void:
		value.text = "%d%%" % v
		Settings.set_value(key, v / 100.0)
		Audio.play(&"ui_move"))
	return slider


func open() -> void:
	show()
	_first.grab_focus()


func close() -> void:
	Audio.play(&"ui_back")
	hide()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause")):
		get_viewport().set_input_as_handled()
		close()
