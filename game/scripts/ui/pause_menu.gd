class_name PauseMenu
extends CanvasLayer
## 잠시 멈춤 (Esc / P): 게임을 멈추고 귀여운 창을 띄운다.
## 계속하기 · 체크포인트에서 다시 · 설정 · 타이틀로 · 그만하기

const TITLE_SCENE := "res://scenes/menu/title.tscn"

var _dim: ColorRect
var _panel: PanelContainer
var _buttons: Array[Button] = []
var _settings: SettingsPanel
var _root: Control


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiTheme.make()
	add_child(_root)
	_dim = ColorRect.new()
	_dim.color = Color(0.08, 0.05, 0.16, 0.55)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	_panel = PanelContainer.new()
	center.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_panel.add_child(box)
	var title := Label.new()
	title.text = "잠시 쉬어 가요"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", UiTheme.ORANGE)
	box.add_child(title)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	box.add_child(spacer)
	for item in [["계속하기", resume], ["체크포인트에서 다시", _restart_checkpoint], ["설정", _open_settings], ["타이틀로", _to_title], ["그만하기", _quit]]:
		var b := Button.new()
		b.text = item[0]
		b.custom_minimum_size = Vector2(320, 54)
		b.pressed.connect(func() -> void:
			Audio.play(&"ui_confirm")
			item[1].call())
		UiTheme.bounce(b)
		box.add_child(b)
		_buttons.append(b)
	var center2 := CenterContainer.new()
	center2.set_anchors_preset(Control.PRESET_FULL_RECT)
	center2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center2)
	_settings = SettingsPanel.new()
	_settings.hide()
	_settings.closed.connect(func() -> void:
		_panel.show()
		_buttons[2].grab_focus())
	center2.add_child(_settings)
	visible = false


func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	visible = true
	_panel.show()
	_settings.hide()
	get_tree().paused = true
	Audio.play(&"pause")
	Audio.set_paused_duck(true)
	_buttons[0].grab_focus()
	# 창이 통 하고 튀어나오게
	_panel.pivot_offset = _panel.size * 0.5
	_panel.scale = Vector2.ONE * 0.85
	create_tween().tween_property(_panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func resume() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	Audio.set_paused_duck(false)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"pause") and not (visible and event.is_action_pressed(&"ui_cancel")):
		return
	if _settings.visible:
		return  # 설정 창이 스스로 닫는다
	get_viewport().set_input_as_handled()
	if visible:
		Audio.play(&"ui_back")
		resume()
	elif _can_pause():
		open()


## 장이 넘어가는 중(화면이 어두울 때)이나 이야기 대화 중에는 멈추지 않는다 (대화는 Esc 로 건너뛴다)
func _can_pause() -> bool:
	var main := get_tree().get_first_node_in_group(&"main")
	if main == null:
		return true
	if main.has_method(&"is_story_active") and main.is_story_active():
		return false
	return not bool(main.get("_transitioning"))


func _restart_checkpoint() -> void:
	resume()
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if player:
		player.respawn()


func _open_settings() -> void:
	_panel.hide()
	_settings.open()


func _to_title() -> void:
	resume()
	Audio.stop_music(0.5)
	get_tree().change_scene_to_file(TITLE_SCENE)


func _quit() -> void:
	get_tree().quit()
