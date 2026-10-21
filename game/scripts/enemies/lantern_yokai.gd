class_name LanternYokai
extends Node2D
## 등불 요괴(초친오바케) 모습: 찢어진 종이 등에 외눈과 갈라진 입, 늘어진 혀.
## 그림 파일 없이 코드로 픽셀 블록을 찍어 그린다 (레벨 지형과 같은 방식). 오른쪽을 보고 그리며,
## 부모(Visual/Fallback)가 좌우로 뒤집는다. 적의 상태를 읽어 움직임을 바꾼다:
##   순찰·추격: 통통 튀며 이동 / 예비 동작: 입을 벌리고 속불이 붉게 이글거림 / 공격: 혀를 앞으로 휘두름
## 좌표: 몸 중심이 (0, 0), 충돌체는 22×30 이라 바닥(발)이 y = +15.

const OUTLINE := Color(0.13, 0.07, 0.09)
const PAPER := Color(0.96, 0.82, 0.55)
const PAPER_LIT := Color(1.0, 0.93, 0.72)
const PAPER_SHADE := Color(0.82, 0.6, 0.36)
const RIB := Color(0.72, 0.5, 0.3)
const WOOD := Color(0.2, 0.12, 0.12)
const WOOD_HI := Color(0.38, 0.24, 0.2)
const MOUTH := Color(0.32, 0.06, 0.1)
const TONGUE := Color(0.88, 0.25, 0.36)
const TONGUE_DARK := Color(0.62, 0.12, 0.22)
const EYE := Color(0.98, 0.97, 0.9)
const PUPIL := Color(0.1, 0.05, 0.08)
const GLOW := Color(1.0, 0.62, 0.22)
const GLOW_ANGRY := Color(1.0, 0.25, 0.15)

var _t := 0.0
var _enemy: Enemy
var _glow: Node2D


func _ready() -> void:
	_enemy = get_parent().get_parent().get_parent() as Enemy  # Lantern → Fallback → Visual → Enemy
	_glow = LanternGlow.new()
	_glow.show_behind_parent = true
	add_child(_glow)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _state() -> int:
	return _enemy.state if _enemy != null else Enemy.EnemyState.PATROL


func _draw() -> void:
	var state := _state()
	var moving := _enemy != null and absf(_enemy.velocity.x) > 1.0
	var windup := state == Enemy.EnemyState.WINDUP
	var attacking := state == Enemy.EnemyState.ATTACK
	# 통통 튀기: 공중에선 위로, 땅에 닿을 때 살짝 납작
	var hop := 0.0
	var squash := 0.0
	if moving and state != Enemy.EnemyState.WINDUP:
		var phase := fmod(_t * 3.2, 1.0)
		hop = -roundf(sin(phase * PI) * 5.0)
		squash = 1.0 if phase < 0.12 or phase > 0.9 else 0.0
	elif windup:
		hop = roundf(sin(_t * 50.0))  # 부르르 떨기
	else:
		hop = -roundf((0.5 + 0.5 * sin(_t * 2.6)) * 2.0)  # 둥실둥실
	var o := Vector2(0.0, hop)
	# 속불 (몸 뒤에서 빛남)
	var fire := 0.75 + 0.25 * sin(_t * 9.0) * sin(_t * 5.3)
	_glow.position = o + Vector2(0, -2)
	_glow.set_meta(&"color", GLOW_ANGRY if windup or attacking else GLOW)
	_glow.set_meta(&"strength", (1.6 if windup or attacking else 1.0) * fire)
	_glow.queue_redraw()
	_draw_handle(o)
	_draw_body(o, squash, fire, windup or attacking)
	_draw_face(o + Vector2(0, squash), windup, attacking)


func _px(x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(roundf(x), roundf(y), w, h), c)


## 등 위의 고리와 줄
func _draw_handle(o: Vector2) -> void:
	_px(o.x - 1, o.y - 21, 2, 4, OUTLINE)
	_px(o.x - 3, o.y - 22, 6, 2, OUTLINE)
	_px(o.x - 2, o.y - 22, 4, 1, WOOD_HI)


## 종이 몸통: 위아래 나무 테 사이의 둥근 통, 가로 살대, 왼쪽 그늘·오른쪽 빛, 위쪽이 찢어져 있다
func _draw_body(o: Vector2, squash: float, fire: float, angry: bool) -> void:
	var top := -15.0 + squash
	var bottom := 11.0
	var cy := (top + bottom) * 0.5
	var half_h := (bottom - top) * 0.5
	var lit := PAPER_LIT.lerp(Color(1.0, 0.7, 0.55), 0.6) if angry else PAPER_LIT
	for row in range(int(top), int(bottom) + 1):
		var k := (float(row) - cy) / (half_h + 1.0)
		var hw := roundf((11.0 + squash) * sqrt(maxf(0.0, 1.0 - k * k)) + 1.0)
		hw = maxf(hw, 5.0)
		var y := o.y + row
		_px(o.x - hw - 1, y, hw * 2 + 2, 1, OUTLINE)
		var paper := PAPER.lerp(lit, clampf((fire - 0.6) * 1.5, 0.0, 1.0))
		if (row - int(top)) % 4 == 2:
			paper = RIB
		_px(o.x - hw, y, hw * 2, 1, paper)
		_px(o.x - hw, y, 3, 1, PAPER_SHADE if (row - int(top)) % 4 != 2 else RIB.darkened(0.2))  # 그늘
		if (row - int(top)) % 4 != 2:
			_px(o.x + hw - 4, y, 2, 1, PAPER_LIT.lightened(0.3))  # 반짝이는 쪽
	# 찢어진 틈 (위쪽 왼편): 안의 불빛이 보인다
	_px(o.x - 6, o.y + top + 3, 3, 1, OUTLINE)
	_px(o.x - 5, o.y + top + 4, 2, 2, GLOW.lightened(0.3) if not angry else GLOW_ANGRY)
	_px(o.x - 4, o.y + top + 6, 1, 1, OUTLINE)
	# 위·아래 나무 테
	_px(o.x - 7, o.y + top - 2, 14, 3, OUTLINE)
	_px(o.x - 6, o.y + top - 1, 12, 1, WOOD_HI)
	_px(o.x - 7, o.y + bottom, 14, 3, OUTLINE)
	_px(o.x - 6, o.y + bottom + 1, 12, 1, WOOD)
	# 아래로 늘어진 술 장식 (흔들흔들)
	var sway := roundf(sin(_t * 4.0) * 1.0)
	_px(o.x - 1 + sway, o.y + bottom + 3, 2, 2, OUTLINE)
	_px(o.x - 1 + sway, o.y + bottom + 3, 1, 1, TONGUE_DARK)


## 외눈과 갈라진 입, 늘어진 혀
func _draw_face(o: Vector2, windup: bool, attacking: bool) -> void:
	# 눈: 플레이어 쪽을 본다 (앞이 +x, 위아래로만 따라 움직임)
	var look_y := 0.0
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if player != null and _enemy != null:
		look_y = clampf((player.global_position.y - _enemy.global_position.y) / 40.0, -1.0, 1.0)
	var ex := o.x + 1
	var ey := o.y - 8
	_px(ex - 1, ey - 1, 9, 8, OUTLINE)
	_px(ex, ey, 7, 6, EYE if not windup else Color(1.0, 0.85, 0.8))
	var blink := fmod(_t, 3.7) < 0.12 and not windup
	if blink:
		_px(ex, ey, 7, 6, PAPER)
		_px(ex, ey + 3, 7, 1, OUTLINE)
	else:
		var pupil := PUPIL if not windup else Color(0.8, 0.05, 0.1)
		_px(ex + 3, ey + 2 + roundf(look_y), 3, 3, pupil)
		_px(ex + 4, ey + 2 + roundf(look_y), 1, 1, EYE)
	# 입: 몸통을 가로지르는 찢어진 틈. 예비 동작·공격 땐 크게 벌어진다
	var open := 4.0 if windup or attacking else 1.0
	var mx := o.x - 3
	var my := o.y + 1
	_px(mx, my, 14, open + 2, OUTLINE)
	_px(mx + 1, my + 1, 12, open, MOUTH)
	for i in 4:  # 들쭉날쭉한 이빨
		_px(mx + 2 + i * 3, my + 1, 1, 1, EYE)
		if open > 2.0:
			_px(mx + 3 + i * 3, my + open, 1, 1, EYE)
	# 혀: 평소엔 아래로 늘어져 흔들리고, 공격 때는 앞으로 길게 휘두른다
	if attacking:
		var reach := 24.0
		_px(mx + 10, my + 2, reach, 3, OUTLINE)
		_px(mx + 10, my + 3, reach - 1, 1, TONGUE)
		_px(mx + 9 + reach, my + 1, 3, 5, OUTLINE)
		_px(mx + 9 + reach, my + 2, 2, 3, TONGUE)
	else:
		var sway := roundf(sin(_t * 3.0) * 1.5)
		var length := 7.0 if windup else 5.0
		_px(mx + 8 + sway * 0.5, my + open + 1, 4, length + 1, OUTLINE)
		_px(mx + 9 + sway * 0.5, my + open + 1, 2, length, TONGUE)
		_px(mx + 9 + sway, my + open + length - 1, 3, 2, TONGUE_DARK)


## 등 속에서 새어 나오는 불빛 (더하기 섞기)
class LanternGlow:
	extends Node2D

	func _ready() -> void:
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = add

	func _draw() -> void:
		var color: Color = get_meta(&"color", Color(1.0, 0.62, 0.22))
		var strength: float = get_meta(&"strength", 1.0)
		for i in 5:
			var t := float(i) / 4.0
			draw_circle(Vector2.ZERO, lerpf(26.0, 8.0, t), Color(color, (0.035 + 0.04 * t) * strength))
