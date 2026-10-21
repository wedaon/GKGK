extends Label
## 체크포인트 알림: 등롱에 불이 붙으면 화면 위쪽 가운데에 그 구간 이름이 잠깐 떴다가 사라진다.
## 구간 이름은 메인(그룹 "main")의 area_name_at() 에서 받는다. 이름이 없으면 "체크포인트".

@export var show_time: float = 1.6
@export var fade_time: float = 0.6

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
	_sub.text = "등롱에 불이 켜졌다"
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


func _on_checkpoint_reached(spawn: Vector2) -> void:
	var main := get_tree().get_first_node_in_group(&"main")
	var area := ""
	if main != null and main.has_method(&"area_name_at"):
		area = main.area_name_at(spawn.x)
	text = "— %s —" % area if area != "" else "체크포인트"
	if _tween != null and _tween.is_valid():
		_tween.kill()
	modulate.a = 1.0
	_tween = create_tween()
	_tween.tween_interval(show_time)
	_tween.tween_property(self, "modulate:a", 0.0, fade_time)
