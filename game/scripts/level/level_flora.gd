class_name LevelFlora
extends Node2D
## 사후세계의 풀과 꽃: 피안화(저승길에 핀다는 붉은 꽃), 억새, 발판 밑으로 늘어진 빛나는 뿌리,
## 지장보살 곁의 바람개비, 강가 갈대, 떠도는 넋. 모두 바람에 흔들리므로 매 프레임 화면 안의 것만 다시 그린다.
## 그림 픽셀 = 월드 2px (타일셋과 같은 크기). 위치는 AsciiLevel 이 정해 준다.
## 꽃·풀 모양은 처음 한 번 작은 그림(텍스처)으로 구워 두고, 매 프레임엔 그 그림을 기울이거나 비틀어 붙이기만 한다
## (픽셀마다 사각형을 그리면 화면에 꽃이 많을 때 프레임 비용이 커진다).

const PX := LevelProps.PX
# 피안화
const PETAL := Color("d42a3c")
const PETAL_LIGHT := Color("f05a64")
const PETAL_DARK := Color("7c1028")
const STAMEN := Color("ff9aa6")
const STEM := Color("2f6a5a")
const STEM_DARK := Color("1d4440")
# 억새·갈대
const BLADE_DARK := Color("3a4a86")
const BLADE := Color("5f74b0")
const BLADE_TIP := Color("9cc8e8")
const PLUME := Color("dfe8f4")
const REED := Color("1f3c4c")
const REED_HEAD := Color("4a3446")
# 뿌리
const ROOT := Color("1a1638")
const ROOT_TIP := Color("7fe6ff")
const VARIANTS := 8

## (윗면 가운데 x, 윗면 y, 씨앗)
var flowers := PackedVector3Array()
var grass := PackedVector3Array()
var reeds := PackedVector3Array()
## (밑면 가운데 x, 밑면 y, 씨앗)
var roots := PackedVector3Array()
## 바람개비 꽂힌 자리 (발 위치)
var pinwheels := PackedVector2Array()
## 떠도는 넋 (발 위치 x, y, 씨앗)
var souls := PackedVector3Array()

var _t := 0.0

## 구워 둔 그림: 종류 이름 → [Baked, ...] (모든 레벨이 같이 쓴다)
static var _baked := {}


## 구운 그림 한 장과 그 속의 기준점(밑동) 위치
class Baked:
	var texture: Texture2D
	var origin: Vector2

	func _init(image: Image, origin_px: Vector2i) -> void:
		texture = ImageTexture.create_from_image(image)
		origin = Vector2(origin_px)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	_ensure_baked()
	var view := LevelProps.view_rect(self, 48.0)
	for f in flowers:
		if view.has_point(Vector2(f.x, f.y)):
			_flower_patch(f)
	for g in grass:
		if view.has_point(Vector2(g.x, g.y)):
			_bent(_pick("grass", int(g.z)), LevelProps.snap(Vector2(g.x + ((LevelProps.hashi(int(g.z), 9) % 9) - 4) * PX, g.y)), 1.6, 0.16)
	for r in reeds:
		if view.has_point(Vector2(r.x, r.y)):
			_bent(_pick("reed", int(r.z)), LevelProps.snap(Vector2(r.x, r.y)), 1.1, 0.12)
	for r in roots:
		if view.has_point(Vector2(r.x, r.y)):
			_bent(_pick("root", int(r.z)), LevelProps.snap(Vector2(r.x, r.y)), 0.9, -0.1)
	for p in pinwheels:
		if view.has_point(p):
			_pinwheel(p)
	for s in souls:
		if view.grow(60.0).has_point(Vector2(s.x, s.y)):
			_wandering_soul(s)
	draw_set_transform(Vector2.ZERO)


## 바람: 칸 위치마다 위상이 달라 물결처럼 지나간다
func _wind(x: float, speed: float = 1.3) -> float:
	return sin(_t * speed + x * 0.045) + 0.35 * sin(_t * speed * 2.3 + x * 0.11)


func _pick(kind: String, seed: int) -> Baked:
	var list: Array = _baked[kind]
	return list[LevelProps.hashi(seed, 77) % list.size()]


## 밑동을 축으로 비틀어(기울여) 붙인다 — 풀잎 끝이 바람 쪽으로 휜다
func _bent(b: Baked, base: Vector2, speed: float, amount: float) -> void:
	draw_set_transform_matrix(Transform2D(0.0, Vector2(PX, PX), _wind(base.x, speed) * amount, base))
	draw_texture(b.texture, -b.origin)


## 피안화 2~4송이: 송이마다 따로 흔들린다
func _flower_patch(f: Vector3) -> void:
	var seed := int(f.z)
	var count := 2 + LevelProps.hashi(seed, 3) % 3
	for i in count:
		var dx := (LevelProps.hashi(seed, i * 7 + 1) % 13) - 6
		var base := LevelProps.snap(Vector2(f.x + dx * PX, f.y))
		var b := _pick("flower", seed * 5 + i)
		draw_set_transform(base, _wind(base.x) * 0.07, Vector2(PX, PX))
		draw_texture(b.texture, -b.origin)


## 바람개비: 가는 막대 끝에서 바람에 돈다 (아이들 넋의 강변에 꽂혀 있는 것)
func _pinwheel(p: Vector2) -> void:
	var base := LevelProps.snap(p)
	draw_set_transform(base)
	draw_rect(Rect2(0, -12 * PX, PX, 12 * PX), LevelProps.WOOD_L)
	var hub := Vector2(0.5, -12.5) * PX
	var spin := _t * (2.5 + 1.5 * sin(_t * 0.4 + p.x))
	var colors := [PETAL, LevelProps.PAPER, Color("5f9ad0"), LevelProps.PAPER]
	for k in 4:
		var a := spin + k * TAU / 4.0
		var dir := Vector2.from_angle(a)
		var side := Vector2.from_angle(a + PI * 0.5)
		draw_colored_polygon(PackedVector2Array([hub, hub + dir * 7.0, hub + dir * 4.0 + side * 4.0]), colors[k])
	draw_rect(Rect2(hub - Vector2(1, 1), Vector2(2, 2)), LevelProps.GOLD)


## 떠도는 넋: 천천히 오가며 떠 있고, 몸 전체가 숨 쉬듯 옅어졌다 짙어진다
func _wandering_soul(s: Vector3) -> void:
	var seed := int(s.z)
	var phase := float(seed % 97) * 0.37
	var drift := sin(_t * 0.18 + phase) * 26.0
	var facing := 1.0 if cos(_t * 0.18 + phase) >= 0.0 else -1.0
	var bob := sin(_t * 1.4 + phase) * 2.0
	var base := LevelProps.snap(Vector2(s.x + drift, s.y - 6.0 + bob))
	var f := 0.75 + 0.25 * sin(_t * 3.1 + phase)
	draw_set_transform(Vector2.ZERO)
	LevelProps.soft_blob(self, base + Vector2(0, -30), Vector2(30, 38), Color(0.7, 0.95, 1.0, 0.1 * f))
	var b: Baked = _baked["ghost"][0]
	draw_set_transform(base, 0.0, Vector2(PX * facing, PX))
	draw_texture(b.texture, -b.origin, Color(1, 1, 1, 0.7 * f))


# ───────────────────────────── 그림 굽기 ─────────────────────────────

static func _ensure_baked() -> void:
	if not _baked.is_empty():
		return
	for kind in ["flower", "grass", "reed", "root"]:
		_baked[kind] = []
	for v in VARIANTS:
		_baked["flower"].append(_bake_flower(v))
		_baked["grass"].append(_bake_grass(v))
		_baked["reed"].append(_bake_reed(v))
		_baked["root"].append(_bake_root(v))
	_baked["ghost"] = [_bake_ghost()]


## 그림 픽셀 좌표(밑동 기준, 위가 음수)로 사각형 칠하기
static func _paint(img: Image, origin: Vector2i, x: int, y: int, w: int, h: int, c: Color) -> void:
	for j in h:
		for i in w:
			var px := origin.x + x + i
			var py := origin.y + y + j
			if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height():
				img.set_pixel(px, py, c)


## 피안화 한 송이: 가는 줄기 끝에 뒤로 말린 붉은 꽃잎과 위로 휘어 뻗은 꽃술
static func _bake_flower(v: int) -> Baked:
	var height := 5 + v % 5
	var img := Image.create(9, height + 5, false, Image.FORMAT_RGBA8)
	var o := Vector2i(4, height + 5)
	_paint(img, o, 0, -height, 1, height, STEM)
	_paint(img, o, 0, -height + 2, 1, 1, STEM_DARK)
	if v % 2 == 0:  # 잎 없는 줄기에 붙은 작은 포
		_paint(img, o, 1, -3, 1, 1, STEM)
	var hy := -height - 1
	_paint(img, o, -2, hy - 1, 5, 2, PETAL)
	_paint(img, o, -3, hy, 1, 1, PETAL)
	_paint(img, o, 3, hy, 1, 1, PETAL)
	_paint(img, o, -3, hy - 2, 1, 1, PETAL_DARK)
	_paint(img, o, 3, hy - 2, 1, 1, PETAL_DARK)
	_paint(img, o, -1, hy - 1, 1, 1, PETAL_LIGHT)
	_paint(img, o, 1, hy, 1, 1, PETAL_LIGHT)
	_paint(img, o, -1, hy + 1, 3, 1, PETAL_DARK)
	_paint(img, o, -4, hy - 3, 1, 1, STAMEN)
	_paint(img, o, 4, hy - 3, 1, 1, STAMEN)
	_paint(img, o, -2, hy - 4, 1, 1, STAMEN)
	_paint(img, o, 2, hy - 4, 1, 1, STAMEN)
	if v % 3 != 0:
		_paint(img, o, 0, hy - 3, 1, 1, STAMEN)
	return Baked.new(img, o)


## 억새 한 포기: 바깥으로 휘는 잎 몇 장, 그중 한두 장 끝에 흰 이삭
static func _bake_grass(v: int) -> Baked:
	var img := Image.create(15, 13, false, Image.FORMAT_RGBA8)
	var o := Vector2i(7, 13)
	var blades := 3 + v % 3
	for i in blades:
		var length := 4 + LevelProps.hashi(v, i + 20) % 6
		var lean := (float(i) / maxf(1.0, blades - 1.0) - 0.5) * 1.6
		for k in length:
			var t := float(k) / length
			var x := int(roundf(lean * k * t * 0.8))
			var c := BLADE_DARK if t < 0.35 else (BLADE if t < 0.8 else BLADE_TIP)
			_paint(img, o, x, -k - 1, 1, 1, c)
		if i == 1 or (i == 3 and length > 6):
			var tip_x := int(roundf(lean * length * 0.8))
			_paint(img, o, tip_x, -length - 2, 1, 2, PLUME)
			_paint(img, o, tip_x + 1, -length - 1, 1, 1, PLUME.darkened(0.2))
	return Baked.new(img, o)


## 강가 갈대: 키 큰 줄기 끝에 어두운 이삭
static func _bake_reed(v: int) -> Baked:
	var img := Image.create(9, 19, false, Image.FORMAT_RGBA8)
	var o := Vector2i(4, 19)
	for i in 4:
		var dx := (LevelProps.hashi(v, i) % 7) - 3
		var length := 9 + LevelProps.hashi(v, i + 5) % 7
		_paint(img, o, dx, -length, 1, length, REED)
		if i % 2 == 0:
			_paint(img, o, dx, -length - 3, 1, 3, REED_HEAD)
	return Baked.new(img, o)


## 발판 밑으로 늘어진 뿌리 1~3가닥, 끝에 혼불 빛 방울 (기준점이 그림 맨 위)
static func _bake_root(v: int) -> Baked:
	var img := Image.create(15, 14, false, Image.FORMAT_RGBA8)
	var o := Vector2i(7, 0)
	var count := 1 + v % 3
	for i in count:
		var dx := (LevelProps.hashi(v, i * 3) % 13) - 6
		var length := 3 + LevelProps.hashi(v, i * 3 + 1) % 9
		var x := dx
		for k in length:
			x = dx + int(roundf(sin(k * 0.9 + v) * 0.6))
			_paint(img, o, x, k, 1, 1, ROOT)
		if LevelProps.hashi(v, i + 40) % 3 != 0:
			_paint(img, o, x, length, 1, 1, ROOT_TIP)
	return Baked.new(img, o)


## 떠도는 넋: 흰 수의에 이마의 세모 천(죽은 이의 표시), 긴 머리, 앞으로 축 늘어뜨린 손,
## 발 대신 뒤로 휘며 흐려지는 꼬리. 그릴 때 전체 투명도를 한 번 더 곱한다.
static func _bake_ghost() -> Baked:
	var img := Image.create(14, 28, false, Image.FORMAT_RGBA8)
	var o := Vector2i(5, 30)
	var robe := Color(0.88, 0.96, 1.0, 0.6)
	var lit := Color(0.97, 1.0, 1.0, 0.86)
	var shade := Color(0.58, 0.7, 0.95, 0.6)
	var hair := Color(0.06, 0.08, 0.18, 0.86)
	var tail := [[-10, -4, 8], [-9, -4, 7], [-8, -5, 6], [-7, -5, 5], [-6, -6, 4], [-5, -6, 3], [-4, -7, 2], [-3, -7, 1]]
	for k in tail.size():
		var row: Array = tail[k]
		_paint(img, o, row[1], row[0], row[2], 1, Color(robe, robe.a * (1.0 - k / 9.0)))
	_paint(img, o, -4, -22, 8, 12, robe)
	_paint(img, o, -4, -22, 1, 12, shade)
	_paint(img, o, 3, -22, 1, 12, lit)
	_paint(img, o, -1, -22, 1, 3, shade)  # 깃 (V 자)
	_paint(img, o, 0, -20, 1, 2, shade)
	_paint(img, o, 1, -22, 1, 1, shade)
	_paint(img, o, -4, -15, 8, 1, shade)  # 허리띠
	_paint(img, o, 2, -20, 4, 2, robe)  # 앞으로 뻗은 팔
	_paint(img, o, 5, -19, 2, 2, lit)
	_paint(img, o, 6, -17, 1, 2, lit)  # 축 늘어진 손
	_paint(img, o, 5, -17, 1, 1, robe)
	_paint(img, o, -2, -28, 5, 6, Color(0.9, 0.97, 1.0, 0.8))  # 얼굴
	_paint(img, o, -3, -29, 5, 2, hair)
	_paint(img, o, -4, -28, 2, 11, hair)
	_paint(img, o, -3, -27, 1, 3, hair)
	_paint(img, o, 2, -26, 1, 4, hair)  # 얼굴을 가리는 앞머리
	_paint(img, o, 0, -28, 3, 1, Color(1, 1, 1, 1))  # 이마의 흰 세모 천
	_paint(img, o, 1, -27, 1, 1, Color(1, 1, 1, 1))
	return Baked.new(img, o)
