class_name TitleSky
extends Control
## 타이틀 배경: 보랏빛 밤하늘, 옥토끼가 떡방아 찧는 큰 달, 반짝이는 별, 위로 떠오르는 넋 불빛, 흩날리는 꽃잎.
## 무섭지 않고 포근한 사후세계 밤 (귀여운 분위기).

const SKY_TOP := Color("1b1440")
const SKY_BOTTOM := Color("5a3570")
const MOON := Color("fff3d6")
const HILL_FAR := Color("2c2152")
const HILL_NEAR := Color("1d1638")
const WISP_COLORS := [Color("8fe8ff"), Color("ffb3d9"), Color("fff0a8")]

## 이야기 무대에서 쓰는 조절값: 달 크기(큰 보름달), 떠오르는 넋 불빛의 진하기(넋이 사라진 밤엔 0)
var moon_scale := 1.0
var wisp_alpha := 1.0

var _t := 0.0
var _stars: Array[Vector3] = []
var _wisps: Array[Dictionary] = []
var _petals: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.seed = 7
	for i in 90:
		_stars.append(Vector3(_rng.randf(), _rng.randf() * 0.62, _rng.randf() * TAU))
	for i in 16:
		_wisps.append({"x": _rng.randf(), "y": _rng.randf(), "s": _rng.randf_range(0.02, 0.05), "r": _rng.randf_range(10, 22), "c": WISP_COLORS[i % 3], "ph": _rng.randf() * TAU})
	for i in 22:
		_petals.append({"x": _rng.randf(), "y": _rng.randf(), "vx": _rng.randf_range(0.02, 0.05), "vy": _rng.randf_range(0.03, 0.07), "ph": _rng.randf() * TAU})


func _process(delta: float) -> void:
	_t += delta
	for w in _wisps:
		w["y"] = fposmod(w["y"] - w["s"] * delta, 1.0)
	for p in _petals:
		p["x"] = fposmod(p["x"] + p["vx"] * delta, 1.0)
		p["y"] = fposmod(p["y"] + p["vy"] * delta, 1.0)
	queue_redraw()


func _draw() -> void:
	var s := size
	# 하늘: 위에서 아래로 띠 모양 그라데이션 (픽셀 게임 느낌으로 계단지게)
	var bands := 24
	for i in bands:
		var k := float(i) / (bands - 1)
		draw_rect(Rect2(0, s.y * i / bands, s.x, s.y / bands + 1), SKY_TOP.lerp(SKY_BOTTOM, k))
	# 별 (깜빡임)
	for st in _stars:
		var a := 0.35 + 0.65 * (0.5 + 0.5 * sin(_t * 1.8 + st.z))
		var p := Vector2(st.x * s.x, st.y * s.y).snapped(Vector2(3, 3))
		draw_rect(Rect2(p, Vector2(3, 3)), Color(1, 0.96, 0.88, a * 0.8))
	# 달과 달무리
	var moon := Vector2(s.x * 0.8, s.y * 0.24)
	var mr := 78.0 * moon_scale
	LevelProps.soft_blob(self, moon, Vector2(230, 230) * moon_scale, Color(1, 0.9, 0.75, 0.18))
	LevelProps.soft_blob(self, moon, Vector2(140, 140) * moon_scale, Color(1, 0.92, 0.8, 0.22))
	draw_circle(moon, mr, MOON)
	LevelProps.moon_rabbit(self, moon, mr, _t, Color("f1dfbd"))  # 게임 배경 달과 같은 옥토끼 떡방아
	# 먼 산 · 가까운 언덕 (계단진 실루엣)
	_hills(s, s.y * 0.66, 70.0, 0.006, HILL_FAR, 1.3)
	_hills(s, s.y * 0.76, 50.0, 0.009, HILL_NEAR, 4.1)
	# 넋 불빛 (부드럽게 흔들리며 떠오름)
	for w in _wisps:
		var p := Vector2(w["x"] * s.x + sin(_t * 1.3 + w["ph"]) * 18.0, w["y"] * s.y)
		var c: Color = w["c"]
		LevelProps.soft_blob(self, p, Vector2.ONE * w["r"] * 2.6, Color(c, 0.22 * wisp_alpha))
		LevelProps.soft_blob(self, p, Vector2.ONE * w["r"], Color(c, 0.75 * wisp_alpha))
	# 꽃잎
	for pt in _petals:
		var p := Vector2(pt["x"] * s.x, pt["y"] * s.y + sin(_t * 2.0 + pt["ph"]) * 10.0).snapped(Vector2(3, 3))
		draw_rect(Rect2(p, Vector2(6, 3)), Color("ff9fc0"))
		draw_rect(Rect2(p + Vector2(3, 3), Vector2(3, 3)), Color("ff7fa8"))


func _hills(s: Vector2, base: float, amp: float, freq: float, color: Color, seed_phase: float) -> void:
	var step := 12.0
	var x := 0.0
	while x < s.x:
		var h := base - amp * (0.5 + 0.5 * sin(x * freq + seed_phase) * cos(x * freq * 0.37 + seed_phase * 2.0))
		h = snappedf(h, 6.0)
		draw_rect(Rect2(x, h, step, s.y - h), color)
		x += step
