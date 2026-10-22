class_name TitleCard
extends Control
## 장 제목 카드: 새 장이 시작되면 화면 가운데에 "제1장 / 넋의 산길 / 부제"가 천천히 떴다가 사라진다.
## 이야기 없이 마지막 장을 지나면(테스트) 끝맺음 카드도 같은 자리에 띄운다. 평소 엔딩은 StoryStage.

const INK := Color(0.9, 0.96, 1.0)
const ACCENT := Color(0.86, 0.2, 0.26)
const SUB := Color(0.62, 0.78, 0.95)

@export var fade_in: float = 0.9
@export var hold: float = 2.6
@export var fade_out: float = 1.2

var _chapter: Label
var _title: Label
var _subtitle: Label
var _tween: Tween


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chapter = _make_label(20, SUB, -74.0)
	_title = _make_label(52, INK, -44.0)
	_subtitle = _make_label(18, SUB, 30.0)
	modulate.a = 0.0


func _make_label(font_size: int, color: Color, y: float) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.anchor_left = 0.5
	label.anchor_right = 0.5
	label.anchor_top = 0.5
	label.anchor_bottom = 0.5
	label.offset_left = -400.0
	label.offset_right = 400.0
	label.offset_top = y
	label.offset_bottom = y + font_size * 1.4
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_outline_color", Color(0.01, 0.02, 0.07, 0.9))
	label.add_theme_constant_override(&"outline_size", maxi(4, int(font_size / 6.0)))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func show_chapter(chapter: String, title: String, subtitle: String) -> void:
	_chapter.text = chapter
	_title.text = title
	_subtitle.text = subtitle
	_play()


func show_ending() -> void:
	_chapter.text = "쓰담쓰담 넋길"
	_title.text = "— 끝 —"
	_subtitle.text = "모든 넋이 하늘로 올라갔다"
	_play()


func is_showing() -> bool:
	return modulate.a > 0.01


func _play() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	queue_redraw()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, fade_in).from(0.0)
	_tween.tween_interval(hold)
	_tween.tween_property(self, "modulate:a", 0.0, fade_out)


func _draw() -> void:
	# 제목 아래 붉은 가는 선과 양끝의 작은 혼불 점
	var c := size * 0.5
	var w := 150.0
	draw_rect(Rect2(c.x - w, c.y + 22.0, w * 2.0, 2.0), Color(ACCENT, 0.85))
	draw_rect(Rect2(c.x - w - 8.0, c.y + 21.0, 4.0, 4.0), Color(SUB, 0.9))
	draw_rect(Rect2(c.x + w + 4.0, c.y + 21.0, 4.0, 4.0), Color(SUB, 0.9))
