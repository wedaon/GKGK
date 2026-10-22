class_name LevelLights
extends Node2D
## 레벨의 빛 번짐 (더하기 섞기): 석등의 푸른 혼불, 다리 초롱, 체크포인트 석등의 주황 불과 그 곁을 도는 넋들,
## 저승문 안쪽의 빛 장막. 체크포인트에 불이 붙는 순간엔 빛 고리가 퍼지고 넋들이 모여든다.

const SPIRIT := Color(0.7, 0.95, 1.0)
const WARM := Color(1.0, 0.62, 0.28)
const WARM_CORE := Color(1.0, 0.86, 0.6)
const BURST_TIME := 1.4

var level: AsciiLevel

var _t := 0.0
var _stone_lanterns := PackedVector2Array()
var _hokora := PackedVector2Array()
var _lamps := PackedVector2Array()
## {"pos": Vector2, "age": float}
var _bursts: Array[Dictionary] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # 부드러운 빛 그림은 매끈하게
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = add
	z_index = 4
	if level != null:
		for feet in level.decor_positions("L"):
			_stone_lanterns.append(LevelProps.snap(feet) + Vector2(0, -19.5) * LevelProps.PX)
		for feet in level.decor_positions("H"):
			_hokora.append(LevelProps.snap(feet) + Vector2(0, -7) * LevelProps.PX)
		_lamps = level.bridge_lamps()
	GameEvents.checkpoint_reached.connect(_on_checkpoint_reached)


func _process(delta: float) -> void:
	_t += delta
	for i in range(_bursts.size() - 1, -1, -1):
		_bursts[i]["age"] += delta
		if _bursts[i]["age"] >= BURST_TIME:
			_bursts.remove_at(i)
	queue_redraw()


func _on_checkpoint_reached(_spawn: Vector2) -> void:
	if level == null:
		return
	for checkpoint in level.checkpoint_states():
		if checkpoint["active"]:
			_bursts.append({"pos": LevelProps.checkpoint_light(checkpoint["feet"]), "age": 0.0})


func _draw() -> void:
	if level == null:
		return
	var view := LevelProps.view_rect(self, 120.0)
	for i in _stone_lanterns.size():
		var p := _stone_lanterns[i]
		if view.has_point(p):
			var flicker := 0.8 + 0.2 * sin(_t * 7.0 + i * 1.3) * sin(_t * 4.3 + i)
			_halo(p, 26.0, SPIRIT, 0.10 * flicker)
	for i in _hokora.size():
		if view.has_point(_hokora[i]):
			_halo(_hokora[i], 16.0, SPIRIT, 0.12)
	for i in _lamps.size():
		var p := _lamps[i]
		if view.has_point(p):
			var flicker := 0.85 + 0.15 * sin(_t * 9.0 + i * 2.1)
			_halo(p, 18.0, WARM, 0.14 * flicker)
	for checkpoint in level.checkpoint_states():
		var p := LevelProps.checkpoint_light(checkpoint["feet"])
		if not view.has_point(p):
			continue
		if checkpoint["active"]:
			var flicker := 0.85 + 0.15 * sin(_t * 8.0) * sin(_t * 5.1)
			_halo(p, 54.0, WARM, 0.16 * flicker)
			_halo(p, 14.0, WARM_CORE, 0.35 * flicker)
			_orbiting_souls(p)
		else:
			_halo(p, 16.0, SPIRIT, 0.05)
	for feet in level.exits:
		if view.intersects(Rect2(feet - Vector2(90, 190), Vector2(180, 200))):
			_gate_curtain(feet)
	for burst in _bursts:
		_burst(burst["pos"], burst["age"] / BURST_TIME)


## 부드러운 빛 번짐
func _halo(p: Vector2, radius: float, color: Color, strength: float) -> void:
	LevelProps.soft_blob(self, p, Vector2(radius, radius), Color(color, strength * 1.6))
	LevelProps.soft_blob(self, p, Vector2(radius, radius) * 0.45, Color(color, strength * 1.2))


## 불 켜진 체크포인트 석등 곁을 도는 넋 4개 (꼬리를 끌며 타원을 그린다)
func _orbiting_souls(center: Vector2) -> void:
	for i in 4:
		var a := _t * (0.9 + i * 0.13) + i * TAU / 4.0
		var radius := Vector2(26.0 + 4.0 * sin(_t + i), 12.0)
		for trail in 4:
			var at := a - trail * 0.12
			var p := center + Vector2(cos(at) * radius.x, sin(at) * radius.y - 4.0)
			var alpha := (0.7 if trail == 0 else 0.25 / trail) * (0.6 + 0.4 * sin(at))
			draw_rect(Rect2(p.round(), Vector2(2, 2)), Color(SPIRIT, alpha))
		var head := center + Vector2(cos(a) * radius.x, sin(a) * radius.y - 4.0)
		LevelProps.soft_blob(self, head + Vector2.ONE, Vector2(7.0, 7.0), Color(SPIRIT, 0.2))


## 저승문 안쪽: 위로 흐르는 빛 장막과 빨려 드는 넋 조각
func _gate_curtain(feet: Vector2) -> void:
	var base := LevelProps.snap(feet) + Vector2(0, -5 * LevelProps.PX)
	var half := 26.0 * LevelProps.PX
	var height := 72.0 * LevelProps.PX
	# 전체에 옅은 빛
	_vertical_gradient(base.x - half, base.x + half, base.y, base.y - height, Color(SPIRIT, 0.10))
	# 흐르는 띠
	for i in 7:
		var phase := fposmod(_t * 0.07 + i * 0.143, 1.0)
		var x := base.x - half + phase * half * 2.0
		var w := 6.0 + 4.0 * sin(i * 1.7 + _t)
		var strength := 0.12 * sin(phase * PI)
		_vertical_gradient(x - w, x + w, base.y, base.y - height * (0.7 + 0.3 * sin(i + _t * 0.5)), Color(SPIRIT, strength))
	# 바닥 빛 웅덩이
	LevelProps.soft_blob(self, base, Vector2(half * 1.4, half * 0.35), Color(SPIRIT, 0.22))
	# 문 안으로 떠오르는 넋 조각
	for i in 14:
		var life := fposmod(_t * 0.25 + i * 0.0714, 1.0)
		var x := base.x + sin(i * 2.3) * half * 0.9 * (1.0 - life * 0.6)
		var y := base.y - life * height
		draw_rect(Rect2(Vector2(x, y).round(), Vector2(2, 2)), Color(SPIRIT, 0.8 * sin(life * PI)))


func _vertical_gradient(x1: float, x2: float, y_bottom: float, y_top: float, color: Color) -> void:
	draw_polygon(PackedVector2Array([Vector2(x1, y_bottom), Vector2(x2, y_bottom), Vector2(x2, y_top), Vector2(x1, y_top)]),
		PackedColorArray([color, color, Color(color, 0.0), Color(color, 0.0)]))


## 불이 붙는 순간: 퍼지는 빛 고리 + 사방에서 모여드는 넋
func _burst(p: Vector2, k: float) -> void:
	var ring := 12.0 + 90.0 * (1.0 - pow(1.0 - k, 3.0))
	draw_arc(p, ring, 0.0, TAU, 48, Color(WARM, 0.5 * (1.0 - k)), 3.0)
	_halo(p, 30.0 + 40.0 * k, WARM_CORE, 0.25 * (1.0 - k))
	for i in 10:
		var dir := Vector2.from_angle(i * TAU / 10.0 + 0.4)
		var travel := clampf(k * 1.4, 0.0, 1.0)
		var q := p + dir * 110.0 * (1.0 - travel * travel) + Vector2(0, -sin(travel * PI) * 10.0)
		draw_rect(Rect2(q.round(), Vector2(2, 2)), Color(SPIRIT, 0.9 * (1.0 - travel)))
