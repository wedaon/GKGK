class_name StoryNpc
extends Node2D
## 이야기 속 인물: 할머니 넋 · 아이 넋(Gemini 시안 그림, SoulArt) · 두꺼비 뱃사공(소품과 같은 픽셀 그림을 코드로).
## 넋은 반투명하게 둥실 떠 있고, 대화 연출(StoryDirector)에 따라 바람개비를 고치거나 넋 불빛이 되어 사라진다.
## 그림은 오른쪽을 보고, facing = -1 이면 노드를 뒤집어 왼쪽(여우비가 오는 쪽)을 본다.
## 대화 중(게임이 멈췄을 때)에도 움직이도록 항상 처리한다.

const PX := LevelProps.PX
## 넋 그림은 조금 비치게
const SOUL_TINT := Color(1, 1, 1, 0.93)
# 두꺼비
const TOAD_D := Color("34442a")
const TOAD_M := Color("5b7040")
const TOAD_L := Color("8ea462")
const BELLY := Color("e2d8a4")
const BELLY_SHADE := Color("b6ad7c")
const EYE_WHITE := Color("fff6d8")
const PUPIL := Color("1a1420")
const MOUTH := Color("2a1a20")
const HAT := Color("d8b46a")
const HAT_D := Color("9c7838")
const HAT_L := Color("f2dc9e")

@export var id: StringName = &"grandma"
@export var facing: int = -1
## 다가오라는 표시 (머리 위 "…" 말풍선)
var beckon := false
var pinwheel_fixed := false
var pinwheel_spinning := false
var _t := 0.0
var _spin := 0.0
var _fade := 1.0
var _gone := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 8
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # 넋 그림은 부드럽게 (뱃사공은 사각형이라 상관없음)
	scale.x = -1.0 if facing < 0 else 1.0
	_t = position.x * 0.01


func is_soul() -> bool:
	return id != &"ferryman"


## 머리 위 (말풍선이 뜨는 자리, 전역 좌표)
func head_position() -> Vector2:
	var height := 26.0 * PX if id == &"ferryman" else SoulArt.height(id) + 2.0
	return global_position + Vector2(0, -height + _float_offset())


## 몸 가운데 (넋 불빛으로 바뀌는 자리, 전역 좌표)
func body_position() -> Vector2:
	var height := 26.0 * PX if id == &"ferryman" else SoulArt.height(id)
	return global_position + Vector2(0, -height * 0.5 + _float_offset())


## 사라진다 (넋 불빛이 되어 떠날 때)
func vanish() -> void:
	_gone = true
	beckon = false


func is_gone() -> bool:
	return _gone


func _process(delta: float) -> void:
	_t += delta
	if pinwheel_spinning:
		_spin += delta * (7.0 + 3.0 * sin(_t * 0.7))
	if _gone:
		_fade = maxf(0.0, _fade - delta / 0.5)
		modulate.a = _fade
		if _fade <= 0.0:
			hide()
	queue_redraw()


func _float_offset() -> float:
	return (-3.0 + sin(_t * 1.6) * 1.5) * PX if is_soul() else 0.0


func _draw() -> void:
	if _fade <= 0.0:
		return
	var lift := Vector2(0, _float_offset())
	match id:
		&"grandma":
			_soul_glow(lift + Vector2(0, -SoulArt.height(id) * 0.5))
			SoulArt.draw(self, &"grandma", lift, 1.0, false, SOUL_TINT)
		&"child":
			_soul_glow(lift + Vector2(0, -SoulArt.height(id) * 0.5))
			if pinwheel_fixed:  # 고친 바람개비는 코드가 그려 돌린다
				SoulArt.draw(self, &"child_hand", lift, 1.0, false, SOUL_TINT)
				_pinwheel(lift + (SoulArt.PINWHEEL_HUB - SoulArt.ANCHORS[&"child_hand"]) * SoulArt.SCALE)
			else:
				SoulArt.draw(self, &"child", lift, 1.0, false, SOUL_TINT)
		&"ferryman":
			_draw_ferryman(Vector2.ZERO)
	if beckon:
		_draw_beckon()


func _p(o: Vector2, x: float, y: float, w: float, h: float, c: Color) -> void:
	LevelProps.px(self, o, x, y, w, h, c)


func _soul_glow(center: Vector2) -> void:
	var f := 0.8 + 0.2 * sin(_t * 2.7)
	LevelProps.soft_blob(self, center, Vector2(30, 36), Color(0.7, 0.95, 1.0, 0.16 * f))


## 고친 바람개비: 알록달록한 날개 넷이 돈다 (그림 속 바람개비와 같은 크기)
func _pinwheel(hub: Vector2) -> void:
	var colors := [LevelProps.RED_L, LevelProps.PAPER, Color("5f9ad0"), LevelProps.PAPER]
	for k in 4:
		var color: Color = colors[k]
		var a := _spin + k * TAU / 4.0
		var dir := Vector2.from_angle(a)
		var side := Vector2.from_angle(a + PI * 0.5)
		var length := SoulArt.PINWHEEL_RADIUS * SoulArt.SCALE * 1.2
		draw_colored_polygon(PackedVector2Array([hub, hub + dir * length, hub + dir * length * 0.55 + side * length * 0.55]), color)
	draw_circle(hub, 1.2, LevelProps.GOLD)


## 두꺼비 뱃사공: 큰 삿갓 아래로 졸린 눈, 넓적한 입, 긴 삿대를 쥐고 쭈그려 앉았다
func _draw_ferryman(o: Vector2) -> void:
	var breathe := 1.0 if fposmod(_t, 2.6) < 1.3 else 0.0  # 숨 쉴 때 배가 1점 부푼다
	# 삿대 (뒤쪽에 비스듬히)
	for i in 38:
		_p(o, 10 + floorf(i * 3.0 / 38.0), -i, 1, 1, LevelProps.WOOD_L if i % 9 != 0 else LevelProps.WOOD_M)
	# 몸통
	_p(o, -8, -1, 16, 1, TOAD_D)
	_p(o, -9, -10, 18, 9, TOAD_M)
	_p(o, -8, -12, 16, 2, TOAD_M)
	_p(o, -6, -13, 12, 1, TOAD_M)
	_p(o, -5, -13, 9, 1, TOAD_L)
	_p(o, -8, -12, 2, 1, TOAD_L)
	_p(o, -9, -10, 1, 9, TOAD_D)
	_p(o, -7, -8, 1, 1, TOAD_D)  # 무늬
	_p(o, -6, -4, 1, 1, TOAD_D)
	_p(o, 7, -6, 1, 1, TOAD_D)
	# 배
	_p(o, -5 - breathe, -8, 10 + breathe * 2.0, 7, BELLY)
	_p(o, -5 - breathe, -2, 10 + breathe * 2.0, 1, BELLY_SHADE)
	# 발과 삿대 쥔 손
	_p(o, -10, -2, 3, 2, TOAD_L)
	_p(o, 6, -2, 3, 2, TOAD_L)
	_p(o, 7, -9, 3, 3, TOAD_M)
	_p(o, 9, -9, 2, 2, TOAD_L)
	# 넓적한 입 (끝이 살짝 올라감)
	_p(o, -6, -10, 12, 1, MOUTH)
	_p(o, -7, -11, 1, 1, MOUTH)
	_p(o, 6, -11, 1, 1, MOUTH)
	# 눈: 머리 위로 볼록, 눈꺼풀이 반쯤 덮은 졸린 눈 (가끔 깜빡)
	var blink := fposmod(_t + 1.1, 4.3) < 0.15
	for ex: float in [-6.0, 2.0]:
		_p(o, ex, -17, 4, 4, TOAD_M)
		_p(o, ex, -17, 4, 1, TOAD_L)
		if not blink:
			_p(o, ex, -15, 4, 2, EYE_WHITE)
			_p(o, ex + 2, -15, 2, 2, PUPIL)
		else:
			_p(o, ex, -14, 4, 1, TOAD_D)
	# 삿갓 (챙이 눈 위를 살짝 가린다)
	_p(o, -12, -18, 24, 1, HAT)
	_p(o, -11, -17, 22, 1, HAT_D)
	_p(o, -8, -20, 16, 2, HAT)
	_p(o, -5, -22, 10, 2, HAT)
	_p(o, -2, -23, 4, 1, HAT_L)
	_p(o, -12, -18, 6, 1, HAT_L)
	_p(o, -8, -20, 4, 1, HAT_L)
	for k in 4:  # 엮은 결
		_p(o, -6 + k * 4, -19 - (k % 2), 1, 1, HAT_D)


## 머리 위 "…" 말풍선 (다가오라는 표시)
func _draw_beckon() -> void:
	var head := head_position() - global_position
	head.x *= scale.x
	var bob := roundf(sin(_t * 3.0) * 1.5)
	var o := LevelProps.snap(head + Vector2(0, -10 + bob))
	_p(o, -6, -6, 12, 6, Color(1, 0.99, 0.95, 0.95))
	_p(o, -5, -7, 10, 1, Color(1, 0.99, 0.95, 0.95))
	_p(o, -5, 0, 10, 1, Color(1, 0.99, 0.95, 0.95))
	_p(o, -1, 1, 2, 1, Color(1, 0.99, 0.95, 0.95))
	for k in 3:
		var lit := int(_t * 3.0) % 3 == k
		_p(o, -4 + k * 3, -4, 2, 2, UiTheme.ORANGE if lit else UiTheme.PLUM_SOFT)
