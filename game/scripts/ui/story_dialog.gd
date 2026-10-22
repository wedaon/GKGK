class_name StoryDialog
extends CanvasLayer
## 이야기 대화창: 화면 아래 크림색 둥근 창에 말하는 이 이름표와 대사가 한 글자씩 나온다.
## 클릭 · Space · Enter · J 로 넘기고(글자가 나오는 중이면 한 줄을 다 보여 줌), Esc 로 남은 대사를 건너뛴다.
## 대사가 떠 있는 동안은 게임을 멈춘다. 마지막 대사를 넘긴 뒤 누르고 있던 버튼을 떼야 게임이 다시 움직인다
## (대화를 넘긴 클릭이 그대로 총을 쏘거나 점프하지 않게).
## 떠도는 넋의 혼잣말(whisper)은 게임을 멈추지 않고, 그 넋 머리 위에 작은 말풍선으로 띄운다.

## 대사 한 줄이 시작될 때 (번호, [말하는 이, 글, 연출]). 건너뛴 줄도 차례로 알린다 — 연출이 끝 상태에 닿도록.
signal line_started(index: int, line: Array)
signal finished

const CHARS_PER_SECOND := 42.0
const BOX_SIZE := Vector2(880, 150)
const BOTTOM_MARGIN := 28.0
const NARRATION := Color("6a5070")

var _root: Control
var _box: PanelContainer
var _name_tag: PanelContainer
var _name_label: Label
var _text: Label
var _arrow: Label
var _hint: Label
var _active := false
var _typing := false
var _skip := false
var _shown := 0.0
var _t := 0.0
## 넘기기 입력이 들어오면 울린다
signal _advanced
## 말풍선: {"node": Control, "world": Vector2, "age": float, "life": float}
var _bubbles: Array[Dictionary] = []


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiTheme.make()
	add_child(_root)
	_box = PanelContainer.new()
	var style := UiTheme._box(UiTheme.PANEL, UiTheme.ORANGE, 4, 24, 10)
	style.content_margin_left = 40
	style.content_margin_right = 40
	style.content_margin_top = 30
	style.content_margin_bottom = 22
	_box.add_theme_stylebox_override(&"panel", style)
	_box.custom_minimum_size = BOX_SIZE
	_box.anchor_left = 0.5
	_box.anchor_right = 0.5
	_box.anchor_top = 1.0
	_box.anchor_bottom = 1.0
	_box.offset_left = -BOX_SIZE.x * 0.5
	_box.offset_right = BOX_SIZE.x * 0.5
	_box.offset_top = -BOX_SIZE.y - BOTTOM_MARGIN
	_box.offset_bottom = -BOTTOM_MARGIN
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_box)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.add_theme_font_size_override(&"font_size", 25)
	_text.add_theme_color_override(&"font_color", UiTheme.PLUM)
	_text.add_theme_constant_override(&"line_spacing", 6)
	_box.add_child(_text)
	# 이름표: 창 왼쪽 위 모서리에 반쯤 걸친 둥근 띠
	_name_tag = PanelContainer.new()
	_name_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label = Label.new()
	_name_label.add_theme_font_size_override(&"font_size", 21)
	_name_label.add_theme_color_override(&"font_color", Color.WHITE)
	_name_label.add_theme_color_override(&"font_outline_color", Color(0.2, 0.08, 0.15, 0.35))
	_name_label.add_theme_constant_override(&"outline_size", 3)
	_name_tag.add_child(_name_label)
	_root.add_child(_name_tag)
	_arrow = Label.new()
	_arrow.text = "▼"
	_arrow.add_theme_font_size_override(&"font_size", 18)
	_arrow.add_theme_color_override(&"font_color", UiTheme.ORANGE)
	_root.add_child(_arrow)
	_hint = Label.new()
	_hint.text = "클릭 · Space 다음   Esc 건너뛰기"
	_hint.add_theme_font_size_override(&"font_size", 14)
	_hint.add_theme_color_override(&"font_color", Color(1, 0.96, 0.92, 0.7))
	_hint.add_theme_color_override(&"font_outline_color", Color("2a1840"))
	_hint.add_theme_constant_override(&"outline_size", 4)
	_root.add_child(_hint)
	_set_box_visible(false)


func is_active() -> bool:
	return _active


## 마지막 대화를 Esc 로 건너뛰었는지
func was_skipped() -> bool:
	return _skip


## 대사들을 차례로 보여 준다 (끝날 때까지 기다리려면 await). pause_game 이면 그동안 게임을 멈춘다.
func play(lines: Array, pause_game: bool = true) -> void:
	if lines.is_empty():
		return
	while _active:  # 다른 대화가 떠 있으면 끝나길 기다린다
		await finished
	_active = true
	_skip = false
	if pause_game:
		get_tree().paused = true
	_set_box_visible(true)
	_box.modulate.a = 0.0
	create_tween().tween_property(_box, "modulate:a", 1.0, 0.15)
	for i in lines.size():
		var line: Array = lines[i]
		line_started.emit(i, line)
		if _skip:
			continue
		_show_line(line)
		await _advanced
	# 넘긴 클릭·Space 를 뗄 때까지 기다렸다가 다시 움직인다
	_set_box_visible(false)
	while Input.is_action_pressed(&"shoot") or Input.is_action_pressed(&"jump"):
		await get_tree().process_frame
	if pause_game:
		get_tree().paused = false
	_active = false
	finished.emit()


## 떠도는 넋의 혼잣말: world 위치(넋 머리) 위에 말풍선을 차례로 띄운다. 게임은 멈추지 않는다.
func whisper(world: Vector2, lines: Array, each_time: float = 2.4) -> void:
	for i in lines.size():
		var line: Array = lines[i]
		_add_bubble(world, String(line[1]), each_time)
		await get_tree().create_timer(each_time + 0.15, false).timeout


func _show_line(line: Array) -> void:
	var speaker := String(line[0])
	var narration := speaker == ""
	_text.text = String(line[1])
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if narration else HORIZONTAL_ALIGNMENT_LEFT
	_text.add_theme_color_override(&"font_color", NARRATION if narration else UiTheme.PLUM)
	_text.visible_characters = 0
	_shown = 0.0
	_typing = true
	_name_tag.visible = not narration
	if not narration:
		_name_label.text = speaker
		var color := StoryScript.speaker_color(speaker)
		var tag := UiTheme._box(color, color.lightened(0.35), 3, 14, 3)
		tag.content_margin_left = 18
		tag.content_margin_right = 18
		tag.content_margin_top = 4
		tag.content_margin_bottom = 4
		_name_tag.add_theme_stylebox_override(&"panel", tag)
		_name_tag.reset_size()
	Audio.play(&"ui_move")


func _process(delta: float) -> void:
	_t += delta
	if _active and _typing:
		_shown += delta * CHARS_PER_SECOND
		_text.visible_characters = int(_shown)
		if _shown >= _text.get_total_character_count():
			_text.visible_characters = -1
			_typing = false
	_layout()
	_update_bubbles(delta)


func _layout() -> void:
	if not _box.visible:
		return
	var box := _box.get_global_rect()
	_name_tag.position = Vector2(box.position.x + 26.0, box.position.y - _name_tag.size.y * 0.55)
	_arrow.visible = not _typing
	_arrow.position = Vector2(box.end.x - 40.0, box.end.y - 34.0 + sin(_t * 6.0) * 3.0)
	_hint.position = Vector2(box.end.x - _hint.size.x - 6.0, box.position.y - _hint.size.y - 4.0)


func _input(event: InputEvent) -> void:
	if not _active or not _box.visible:
		return
	if event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_skip = true
		_typing = false
		_advanced.emit()
		return
	var advance := false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		advance = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventKey:
		var key := event as InputEventKey
		advance = key.pressed and not key.echo and key.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_J, KEY_E]
	if not advance:
		return
	get_viewport().set_input_as_handled()
	if _typing:
		_typing = false
		_text.visible_characters = -1
	else:
		_advanced.emit()


func _set_box_visible(on: bool) -> void:
	_box.visible = on
	_name_tag.visible = on and _name_tag.visible
	_arrow.visible = on
	_hint.visible = on


# ───────────────────────────── 말풍선 ─────────────────────────────

func _add_bubble(world: Vector2, text: String, life: float) -> void:
	var bubble := PanelContainer.new()
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiTheme._box(Color(1.0, 0.99, 0.96, 0.92), Color("8fd3f0"), 3, 16, 4)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	bubble.add_theme_stylebox_override(&"panel", style)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", 18)
	label.add_theme_color_override(&"font_color", UiTheme.PLUM)
	bubble.add_child(label)
	_root.add_child(bubble)
	bubble.modulate.a = 0.0
	_bubbles.append({"node": bubble, "world": world, "age": 0.0, "life": life})


func _update_bubbles(delta: float) -> void:
	if _bubbles.is_empty():
		return
	var to_screen := get_viewport().get_canvas_transform()
	for i in range(_bubbles.size() - 1, -1, -1):
		var b: Dictionary = _bubbles[i]
		if not get_tree().paused:
			b["age"] += delta
		var node: Control = b["node"]
		var age: float = b["age"]
		var life: float = b["life"]
		if age >= life:
			node.queue_free()
			_bubbles.remove_at(i)
			continue
		node.modulate.a = clampf(minf(age / 0.25, (life - age) / 0.35), 0.0, 1.0)
		var screen: Vector2 = to_screen * (b["world"] as Vector2)
		node.position = (screen - Vector2(node.size.x * 0.5, node.size.y + 6.0 + minf(age, 0.25) * 16.0)).round()
