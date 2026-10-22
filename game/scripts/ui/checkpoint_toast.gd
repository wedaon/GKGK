extends Label
## 체크포인트 알림: 석등에 불이 켜지면 화면 위쪽 가운데에 그 구간 이름이 잠깐 떴다가 사라진다.
## 따라오던 풀린 넋이 그 석등에서 하늘로 올라가면(GameEvents.souls_guided) 아랫줄에 몇 명인지 적는다.
## 구간 이름은 메인(그룹 "main")의 area_name_at() 에서 받는다. 이름이 없으면 "체크포인트".

@export var show_time: float = 1.6
@export var fade_time: float = 0.6

const LIT_TEXT := "석등에 불이 켜졌다"

var _tween: Tween
var _sub: Label


func _ready() -> void:
	text = "체크포인트"
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	offset_left = -300.0
	offset_right = 300.0
	offset_top = 58.0
	add_theme_font_size_override(&"font_size", 26)
	add_theme_color_override(&"font_color", Color(1.0, 0.9, 0.72))
	add_theme_color_override(&"font_outline_color", Color(0.05, 0.02, 0.06, 0.9))
	add_theme_constant_override(&"outline_size", 5)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub = Label.new()
	_sub.text = LIT_TEXT
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.position = Vector2(0.0, 36.0)
	_sub.size = Vector2(600.0, 20.0)
	_sub.add_theme_font_size_override(&"font_size", 14)
	_sub.add_theme_color_override(&"font_color", Color(1.0, 0.7, 0.42))
	_sub.add_theme_color_override(&"font_outline_color", Color(0.05, 0.02, 0.06, 0.9))
	_sub.add_theme_constant_override(&"outline_size", 4)
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sub)
	modulate.a = 0.0
	GameEvents.checkpoint_reached.connect(_on_checkpoint_reached)
	GameEvents.souls_guided.connect(_on_souls_guided)


func _on_checkpoint_reached(spawn: Vector2) -> void:
	var main := get_tree().get_first_node_in_group(&"main")
	var area := ""
	if main != null and main.has_method(&"area_name_at"):
		area = main.area_name_at(spawn.x)
	text = "— %s —" % area if area != "" else "체크포인트"
	_sub.text = LIT_TEXT
	if _tween != null and _tween.is_valid():
		_tween.kill()
	modulate.a = 1.0
	_tween = create_tween()
	_tween.tween_interval(show_time)
	_tween.tween_property(self, "modulate:a", 0.0, fade_time)


## 넋들이 석등 불을 따라 올라감: 알림이 떠 있으면 아랫줄에 덧붙인다
func _on_souls_guided(count: int, _position: Vector2) -> void:
	if modulate.a > 0.0:
		_sub.text = "%s · 넋 %d명이 하늘로 올라갔어요" % [LIT_TEXT, count]
