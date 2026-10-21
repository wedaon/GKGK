class_name SpiritRiver
extends Node2D
## 삼도천: 구덩이 밑과 강을 채운 저승의 강물. 두 겹으로 그린다.
##  뒤 층 (front=false, 지형보다 뒤): 깊은 물빛, 수면 위 안개, 떠내려가는 등롱(유등)
##  앞 층 (front=true, 플레이어보다 앞): 반투명 물 — 빠진 플레이어가 물속으로 가라앉아 보인다.
##                                     수면의 물결 반짝임, 달·등롱의 물그림자, 물보라
## 물은 그림일 뿐이고, 빠지면 기존 구덩이 규칙(킬 플레인)대로 처리된다.

const SURFACE := Color("1d4a7a")
const DEEP := Color("060a1e")
const SHINE := Color(0.75, 0.95, 1.0)
const MIST := Color(0.6, 0.85, 1.0)
const LANTERN := Color("ffbf70")
const LANTERN_HI := Color("fff0c8")
const LANTERN_WOOD := Color("2a1c24")
const SPLASH_TIME := 0.8

## 수면들: Rect2(x, 수면 y, 폭, 0)
var spans: Array[Rect2] = []
## 물을 그릴 맨 아래 y
var bottom: float = 0.0
var front: bool = false

var _t := 0.0
## 유등: {"span": int, "phase": float, "speed": float, "seed": int}
var _lanterns: Array[Dictionary] = []
## 물보라: {"pos": Vector2, "age": float, "power": float}
var _splashes: Array[Dictionary] = []
var _player: Node2D
var _last_player_y := INF


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	# 앞·뒤 층이 같은 규칙으로 같은 유등 목록을 만든다 (뒤: 등 몸체, 앞: 물그림자)
	for i in spans.size():
		var count := int(spans[i].size.x / 120.0)
		if spans[i].size.x >= 64.0:
			count = maxi(count, 1)
		for k in count:
			var seed := i * 37 + k * 11
			_lanterns.append({"span": i, "phase": float(k) / maxf(1.0, count) + LevelProps.hashi(seed, 1) % 100 * 0.003,
				"speed": 7.0 + LevelProps.hashi(seed, 2) % 7, "seed": seed})


func _process(delta: float) -> void:
	_t += delta
	if front:
		_watch_player()
		for i in range(_splashes.size() - 1, -1, -1):
			_splashes[i]["age"] += delta
			if _splashes[i]["age"] >= SPLASH_TIME:
				_splashes.remove_at(i)
	queue_redraw()


## 플레이어가 수면을 뚫고 내려가는 순간 물보라
func _watch_player() -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node2D
		if _player == null:
			return
	var y := _player.global_position.y + 15.0  # 발
	for span in spans:
		if _player.global_position.x >= span.position.x and _player.global_position.x <= span.end.x:
			if _last_player_y < span.position.y and y >= span.position.y:
				var speed := 600.0
				var body := _player as CharacterBody2D
				if body != null:
					speed = absf(body.velocity.y)
				_splashes.append({"pos": Vector2(_player.global_position.x, span.position.y), "age": 0.0,
					"power": clampf(speed / 800.0, 0.4, 1.2)})
	_last_player_y = y


func _draw() -> void:
	var view := LevelProps.view_rect(self, 64.0)
	for i in spans.size():
		var span := spans[i]
		if span.end.x < view.position.x or span.position.x > view.end.x or span.position.y > view.end.y or bottom < view.position.y:
			continue
		if front:
			_draw_front(span, view)
		else:
			_draw_back(span)
	if not front:
		for lantern in _lanterns:
			_draw_lantern(lantern, false)
	else:
		for lantern in _lanterns:
			_draw_lantern(lantern, true)
		for splash in _splashes:
			_draw_splash(splash)


func _draw_back(span: Rect2) -> void:
	var y := span.position.y
	var deep_y := minf(y + 220.0, bottom)
	draw_polygon(PackedVector2Array([Vector2(span.position.x, y), Vector2(span.end.x, y), Vector2(span.end.x, deep_y), Vector2(span.position.x, deep_y)]),
		PackedColorArray([SURFACE, SURFACE, DEEP, DEEP]))
	if bottom > deep_y:
		draw_rect(Rect2(span.position.x, deep_y, span.size.x, bottom - deep_y), DEEP)
	# 수면 위로 피어오르는 물안개
	draw_polygon(PackedVector2Array([Vector2(span.position.x, y), Vector2(span.end.x, y), Vector2(span.end.x, y - 44.0), Vector2(span.position.x, y - 44.0)]),
		PackedColorArray([Color(MIST, 0.16), Color(MIST, 0.16), Color(MIST, 0.0), Color(MIST, 0.0)]))


func _draw_front(span: Rect2, view: Rect2) -> void:
	var y := span.position.y
	# 반투명 물: 수면은 비치고 깊을수록 진해진다
	var mid := y + 110.0
	draw_polygon(PackedVector2Array([Vector2(span.position.x, y), Vector2(span.end.x, y), Vector2(span.end.x, mid), Vector2(span.position.x, mid)]),
		PackedColorArray([Color(SURFACE, 0.42), Color(SURFACE, 0.42), Color(DEEP, 0.92), Color(DEEP, 0.92)]))
	if bottom > mid:
		draw_rect(Rect2(span.position.x, mid, span.size.x, bottom - mid), Color(DEEP, 0.96))
	# 수면선과 흘러가는 물결 반짝임
	draw_rect(Rect2(span.position.x, y, span.size.x, 2.0), Color(SHINE, 0.35))
	var x0 := maxf(span.position.x, view.position.x)
	var x1 := minf(span.end.x, view.end.x)
	var step := 14.0
	var x := x0 - fposmod(x0 - span.position.x, step)
	while x < x1:
		var k := int(roundf((x - span.position.x) / step))
		var flow := fposmod(_t * 18.0 + LevelProps.hashi(k, 3) % 40, step * 3.0)
		var dash_x := x + flow - step
		var glint := 0.5 + 0.5 * sin(_t * 2.4 + k * 1.7)
		if dash_x > span.position.x and dash_x + 6.0 < span.end.x:
			draw_rect(Rect2(roundf(dash_x), y + 4.0 + (k % 3) * 4.0, 6.0, 2.0), Color(SHINE, 0.22 * glint))
		x += step
	# 달 그림자: 화면 속 달(배경) 아래로 부서진 빛 기둥
	var moon_x := _moon_world_x()
	if moon_x > span.position.x + 8.0 and moon_x < span.end.x - 8.0:
		for k in 12:
			var w := (14.0 - k) * (0.6 + 0.4 * sin(_t * 3.0 + k * 1.3))
			var wobble := sin(_t * 1.7 + k) * 3.0
			draw_rect(Rect2(roundf(moon_x - w + wobble), y + 6.0 + k * 6.0, roundf(w * 2.0), 2.0), Color(SHINE, 0.26 * (1.0 - k / 12.0)))


## 배경 달이 화면 가로 76% 쯤에 있으므로, 그 화면 위치를 월드 좌표로 바꾼다
func _moon_world_x() -> float:
	var vp := get_viewport()
	if vp == null:
		return -INF
	var inv := vp.get_canvas_transform().affine_inverse()
	return (inv * Vector2(vp.get_visible_rect().size.x * 0.76, 0.0)).x


func _lantern_pos(lantern: Dictionary) -> Vector2:
	var span := spans[int(lantern["span"])]
	var travel := maxf(1.0, span.size.x - 24.0)
	var x := span.position.x + 12.0 + fposmod(float(lantern["phase"]) * travel + _t * float(lantern["speed"]), travel)
	var y := span.position.y + 1.0 + sin(_t * 1.6 + float(lantern["seed"])) * 1.5
	return Vector2(x, y)


## 유등: 나무 받침 위의 종이 등. 기슭 가까이 가면 흐려졌다가 반대편에서 다시 떠오른다.
func _draw_lantern(lantern: Dictionary, reflection: bool) -> void:
	var span := spans[int(lantern["span"])]
	var p := _lantern_pos(lantern)
	var edge := minf(p.x - span.position.x, span.end.x - p.x)
	var fade := clampf((edge - 10.0) / 24.0, 0.0, 1.0)
	if fade <= 0.0:
		return
	var o := LevelProps.snap(p)
	var flicker := 0.85 + 0.15 * sin(_t * 8.0 + float(lantern["seed"]))
	if reflection:
		for k in 6:
			var w := (5.0 - k * 0.6) * (0.7 + 0.3 * sin(_t * 4.0 + k))
			draw_rect(Rect2(roundf(o.x - w), o.y + 4.0 + k * 5.0, roundf(w * 2.0), 2.0), Color(LANTERN, 0.3 * fade * flicker * (1.0 - k / 6.0)))
		return
	LevelProps.soft_blob(self, o + Vector2(0, -6), Vector2(20, 20), Color(LANTERN, 0.3 * fade * flicker))
	draw_rect(Rect2(o.x - 6, o.y - 2, 12, 3), Color(LANTERN_WOOD, fade))
	draw_rect(Rect2(o.x - 4, o.y - 11, 8, 9), Color(LANTERN, fade * flicker))
	draw_rect(Rect2(o.x - 4, o.y - 11, 2, 9), Color(LANTERN_HI, fade * flicker))
	draw_rect(Rect2(o.x - 5, o.y - 13, 10, 2), Color(LANTERN_WOOD, fade))


func _draw_splash(splash: Dictionary) -> void:
	var k: float = splash["age"] / SPLASH_TIME
	var p: Vector2 = splash["pos"]
	var power: float = splash["power"]
	# 수면에 퍼지는 물결 고리 (납작한 타원)
	draw_set_transform(p, 0.0, Vector2(1.0, 0.22))
	draw_arc(Vector2.ZERO, 8.0 + 46.0 * k * power, 0.0, TAU, 32, Color(SHINE, 0.55 * (1.0 - k)), 3.0)
	draw_arc(Vector2.ZERO, 4.0 + 26.0 * k * power, 0.0, TAU, 24, Color(SHINE, 0.35 * (1.0 - k)), 2.0)
	draw_set_transform(Vector2.ZERO)
	# 물방울: 위로 튀었다가 떨어진다
	for i in 12:
		var dir := Vector2(sin(i * 2.4) * (0.4 + 0.6 * float(i % 3) / 2.0), -1.0)
		var t := splash["age"] as float
		var v := dir * Vector2(150.0, 260.0 + (i % 4) * 40.0) * power
		var q := p + v * t + Vector2(0, 700.0) * t * t
		if q.y <= p.y + 2.0:
			draw_rect(Rect2(q.round(), Vector2(2, 2)), Color(SHINE, 0.9 * (1.0 - k)))
