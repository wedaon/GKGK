class_name ShrineBackdrop
extends Node2D
## 사후세계 하늘 배경 (화면 좌표에 그리는 시차 스크롤). CanvasLayer(layer < 0) 아래에 둔다.
## 먼 층일수록 카메라를 덜 따라가서 이동 속도감을 준다.
## 무섭지 않고 포근한 밤 (타이틀 하늘과 같은 결): 보랏빛 하늘과 분홍 노을, 옥토끼가 떡방아 찧는 크림빛 달,
##       파스텔 반짝 별, 하늘을 가로질러 흐르는 넋의 강(은하수처럼 보이는 넋 무리), 몽글몽글 구름,
##       눈 모자를 쓰고 구름 위에 뜬 둥근 섬들, 겹친 산 능선과 안개, 하늘로 오르는 하늘·분홍·노랑 넋 불빛.
## theme 별 먼 풍경:
##   "mountain" — 천 개의 도리이 길이 오르는 먼 산과 신사 실루엣
##   "river"    — 지평선의 넓은 강(삼도천)과 건너편 기슭, 등불 단 나룻배
##   "gate"     — 지평선 한가운데 하늘로 빛기둥을 쏘는 거대한 저승문

const SKY_TOP := Color("0d0a28")
const SKY_MID := Color("1b1546")
const SKY_LOW := Color("30276a")
const HORIZON := Color("553c7c")
const HORIZON_GLOW := Color(1.0, 0.62, 0.82)  # 지평선의 분홍 노을
const MOON := Color("fff3d6")
const MOON_SHADE := Color("efdbb4")  # 달 속 옥토끼
const STAR := Color("fff4dc")
const STAR_TINTS := [Color("ffc2e0"), Color("fff0a0"), Color("a8f0ff")]  # 반짝 별 (분홍·노랑·하늘)
const SOUL := Color(0.7, 0.95, 1.0)
const WISP_TINTS := [Color("8fe8ff"), Color("ffb3d9"), Color("fff0a8")]  # 넋 불빛 (타이틀과 같은 색)
const FAR_MOUNTAIN := Color("282058")
const FAR_RIDGE := Color("1f1848")
const NEAR_RIDGE := Color("171236")
const SILHOUETTE := Color("0e0a22")
const ISLAND_FAR := Color("352d6b")
const ISLAND_NEAR := Color("2b2459")  # 먼 능선(FAR_RIDGE)보다 밝아야 섬 몸통이 묻히지 않는다
const SNOW_CAP := Color("dfe6ff")
const BLOSSOM := Color("ffb3d9")
const TORII_GLOW := Color(1.0, 0.45, 0.4)
const LANTERN := Color(1.0, 0.7, 0.4)
## 구름 한 덩이를 이루는 몽글한 덩어리들: (x, y, 반지름) — 단위는 구름 크기의 10px
const CLOUD_PUFFS := [Vector3(-3.2, 0.6, 1.9), Vector3(-1.4, -0.6, 2.6), Vector3(0.9, -1.1, 3.0),
	Vector3(3.0, -0.1, 2.3), Vector3(4.6, 0.8, 1.6)]

@export var camera_path: NodePath
@export_enum("mountain", "river", "gate") var theme: String = "mountain"

var _camera: Camera2D
var _t := 0.0
var _stars := PackedVector3Array()   # x(0~1), y(0~1), phase
var _flames := PackedVector3Array()  # x(0~1), y(0~1), speed
var _souls := PackedVector4Array()   # u(0~1), v(-1~1), speed, phase
## 떠 있는 섬: x(0~1), y(0~1), 크기, 시차
var _islands: Array[Vector4] = [Vector4(0.12, 0.30, 70.0, 0.025), Vector4(0.46, 0.16, 46.0, 0.015),
	Vector4(0.86, 0.40, 90.0, 0.04), Vector4(0.64, 0.50, 120.0, 0.06)]
## 구름: x(0~1), y(0~1), 크기, 시차 — 높은 구름은 달 뒤로, 낮은 구름은 먼 능선 앞으로
var _clouds: Array[Vector4] = [Vector4(0.06, 0.12, 0.8, 0.01), Vector4(0.34, 0.28, 1.0, 0.015),
	Vector4(0.6, 0.06, 0.7, 0.008), Vector4(0.92, 0.3, 1.1, 0.018),
	Vector4(0.2, 0.5, 1.4, 0.03), Vector4(0.7, 0.56, 1.6, 0.035)]


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # 부드러운 빛 그림은 매끈하게
	_camera = get_node_or_null(camera_path) as Camera2D
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261009
	for i in 110:
		_stars.append(Vector3(rng.randf(), rng.randf() * 0.6, rng.randf() * TAU))
	for i in 14:
		_flames.append(Vector3(rng.randf(), rng.randf(), 0.01 + rng.randf() * 0.015))
	for i in 160:
		var v := rng.randfn(0.0, 0.42)
		_souls.append(Vector4(rng.randf(), clampf(v, -1.0, 1.0), 0.004 + rng.randf() * 0.008, rng.randf() * TAU))


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var size := get_viewport_rect().size
	var cam := _camera.get_screen_center_position() if _camera != null else Vector2.ZERO
	_sky(size)
	# 별: 대부분 작은 점, 열에 하나는 십자로 반짝이는 파스텔 별
	for i in _stars.size():
		var s := _stars[i]
		var x := fposmod(s.x * size.x * 1.5 - cam.x * 0.02, size.x * 1.5)
		var y := s.y * size.y - cam.y * 0.01
		if i % 10 == 0:
			var twinkle := 0.5 + 0.5 * sin(_t * 1.5 + s.z)
			_sparkle(Vector2(x, y).round(), 2.0 + 3.0 * twinkle, Color(STAR_TINTS[(i / 10) % 3], 0.5 + 0.45 * twinkle))
		else:
			draw_rect(Rect2(x, y, 2, 2), Color(STAR, 0.3 + 0.35 * sin(_t * 1.5 + s.z)))
	_soul_river(size, cam)
	for c in _clouds:
		if c.y < 0.4:
			_sky_cloud(size, cam, c)
	_moon(size, cam)
	match theme:
		"mountain":
			_far_mountain_with_torii_path(size, cam)
		"river":
			_far_mountain(size, cam, 0.55, 0.16)
		"gate":
			_great_gate(size, cam)
	_island(size, cam, _islands[0], ISLAND_FAR)
	_island(size, cam, _islands[1], ISLAND_FAR)
	_ridge(size, cam, 0.06, 0.56 if theme != "river" else 0.6, 0.12, FAR_RIDGE, 1.0)
	for c in _clouds:
		if c.y >= 0.4:
			_sky_cloud(size, cam, c)
	_mist_band(size, cam, 0.62, 0.05, 0.07)
	_island(size, cam, _islands[2], ISLAND_NEAR)
	if theme == "river":
		_horizon_river(size, cam)
	else:
		_ridge(size, cam, 0.16, 0.68, 0.1, NEAR_RIDGE, 2.3)
	_island(size, cam, _islands[3], ISLAND_NEAR.darkened(0.2))
	_mist_band(size, cam, 0.74, 0.06, 0.12)
	var base_y := size.y * 0.84 - cam.y * 0.12
	match theme:
		"mountain":
			_shrine_silhouettes(size, cam, base_y)
		"river":
			_far_bank(size, cam, base_y)
		"gate":
			_torii_rows(size, cam, base_y)
	if theme != "river":  # 삼도천은 지평선의 강이 화면 아래까지 이어진다
		draw_rect(Rect2(0, base_y, size.x, size.y), SILHOUETTE)
	# 하늘로 오르는 넋 불빛: 하늘·분홍·노랑 동그란 빛 + 작은 꼬리 (빛 번짐을 먼저 모두 그리고, 몸통을 그다음에)
	var flame_points := PackedVector2Array()
	for i in _flames.size():
		var l := _flames[i]
		var lx := fposmod(l.x * size.x * 1.6 - cam.x * 0.45, size.x * 1.6) - size.x * 0.3
		var ly := fposmod(l.y * size.y - _t * l.z * size.y, size.y * 0.9)
		flame_points.append(Vector2(lx, ly))
		LevelProps.soft_blob(self, Vector2(lx, ly), Vector2(13, 13), Color(WISP_TINTS[i % 3], 0.35))
	for k in flame_points.size():
		var p := flame_points[k]
		var tint: Color = WISP_TINTS[k % 3]
		var sway := sin(_t * 2.0 + _flames[k].x * 20.0) * 3.0
		draw_colored_polygon(PackedVector2Array([p + Vector2(-3, 0), p + Vector2(3, 0), p + Vector2(sway, 11)]), Color(tint, 0.3))
		LevelProps.disc(self, p, 3.5, Color(tint, 0.85))
		LevelProps.disc(self, p + Vector2(-1, -1), 1.3, Color(1, 1, 1, 0.9))


## 하늘: 위는 깊은 보랏빛 남색, 지평선 가까이는 옅은 보랏빛과 분홍 노을
func _sky(size: Vector2) -> void:
	var stops := [[0.0, SKY_TOP], [0.42, SKY_MID], [0.7, SKY_LOW], [0.86, HORIZON], [1.0, SKY_LOW]]
	for i in stops.size() - 1:
		var y0: float = stops[i][0] * size.y
		var y1: float = stops[i + 1][0] * size.y
		var c0: Color = stops[i][1]
		var c1: Color = stops[i + 1][1]
		draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(size.x, y0), Vector2(size.x, y1), Vector2(0, y1)]),
			PackedColorArray([c0, c0, c1, c1]))
	LevelProps.soft_blob(self, Vector2(size.x * 0.5, size.y * 0.82), Vector2(size.x * 0.75, size.y * 0.28), Color(HORIZON_GLOW, 0.09))


## 반짝 별: 가운데 점 + 십자 팔 (팔은 옅게)
func _sparkle(p: Vector2, arm: float, color: Color) -> void:
	draw_rect(Rect2(p - Vector2(1, 1), Vector2(3, 3)), color)
	var faint := Color(color, color.a * 0.55)
	var c := p + Vector2(0.5, 0.5)
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + d * 1.5, c + d * (1.5 + arm), faint, 1.0)


## 넋의 강: 하늘을 비스듬히 가로지르는 띠를 따라 넋 조각들이 천천히 흘러간다
func _soul_river(size: Vector2, cam: Vector2) -> void:
	var shift := -cam.x * 0.015
	var a := Vector2(-0.15 * size.x + shift, 0.66 * size.y)
	var b := Vector2(1.15 * size.x + shift, 0.02 * size.y)
	var bend := Vector2(0.0, -0.12 * size.y)
	var width := 70.0
	# 은은한 띠: 가운데가 밝고 가장자리로 갈수록 투명해지는 띠 (위·아래 두 줄의 사각형을 이어 그림)
	var prev_p := _river_point(a, b, bend, 0.0)
	var prev_n := _river_normal(a, b, bend, 0.0)
	var prev_w := width * (1.0 + 0.15 * sin(_t * 0.2))
	for k in range(1, 33):
		var u := k / 32.0
		var p := _river_point(a, b, bend, u)
		var n := _river_normal(a, b, bend, u)
		var w := width * (1.0 + 0.15 * sin(u * 9.0 + _t * 0.2))
		var core := Color(SOUL, 0.09)
		var clear := Color(SOUL, 0.0)
		for side in [-1.0, 1.0]:
			draw_polygon(PackedVector2Array([prev_p, p, p + n * w * side, prev_p + prev_n * prev_w * side]),
				PackedColorArray([core, core, clear, clear]))
		prev_p = p
		prev_n = n
		prev_w = w
	for s in _souls:
		var u := fposmod(s.x + _t * s.z, 1.0)
		var p := _river_point(a, b, bend, u) + _river_normal(a, b, bend, u) * s.y * width * 1.2
		var twinkle := 0.55 + 0.45 * sin(_t * 2.0 + s.w)
		var alpha := (1.0 - absf(s.y)) * twinkle
		var size_px := 2.0 if absf(s.y) < 0.35 else 1.0
		draw_rect(Rect2(p.round(), Vector2(size_px, size_px)), Color(SOUL, 0.75 * alpha))


func _river_point(a: Vector2, b: Vector2, bend: Vector2, u: float) -> Vector2:
	return a.lerp(b, u) + bend * sin(u * PI)


func _river_normal(a: Vector2, b: Vector2, bend: Vector2, u: float) -> Vector2:
	var d := (b - a) + bend * PI * cos(u * PI)
	return Vector2(-d.y, d.x).normalized()


## 하늘을 천천히 흘러가는 구름 한 덩이 (높은 구름일수록 작고 하늘색에 가깝게)
func _sky_cloud(size: Vector2, cam: Vector2, data: Vector4) -> void:
	var span := size.x * 1.6
	var x := fposmod(data.x * span + _t * (3.0 + data.w * 150.0) - cam.x * data.w, span) - size.x * 0.3
	var y := data.y * size.y - cam.y * data.w * 0.5 + sin(_t * 0.3 + data.x * 7.0) * 2.0
	var near := clampf((data.y - 0.05) / 0.5, 0.0, 1.0)
	var body := Color("1f1950").lerp(Color("2c2563"), near)
	var rim := Color("3a3278").lerp(Color("5a5098"), near)
	_cloud(Vector2(x, y), data.z, body, rim)


## 몽글몽글 구름: 같은 모양을 달빛 색으로 먼저 그리고, 몸통을 조금 아래로 내려 덮어 윗테두리만 빛나게
func _cloud(center: Vector2, s: float, body: Color, rim: Color) -> void:
	var unit := 10.0 * s
	for layer in 2:
		var color := rim if layer == 0 else body
		var o := center + Vector2(0.0, 0.0 if layer == 0 else 3.0 * s)
		for p: Vector3 in CLOUD_PUFFS:
			LevelProps.disc(self, o + Vector2(p.x, p.y) * unit, p.z * unit, color)
		draw_rect(Rect2(o + Vector2(-3.2, 0.6) * unit, Vector2(7.8, 1.8) * unit), color)  # 납작한 밑면


func _moon(size: Vector2, cam: Vector2) -> void:
	var anchor := {"mountain": Vector2(0.76, 0.22), "river": Vector2(0.7, 0.2), "gate": Vector2(0.5, 0.16)}[theme] as Vector2
	var moon := Vector2(size.x * anchor.x - cam.x * 0.01, size.y * anchor.y - cam.y * 0.01)
	var r := size.y * 0.11
	LevelProps.soft_blob(self, moon, Vector2(r, r) * 2.6, Color(MOON, 0.2))
	LevelProps.soft_blob(self, moon, Vector2(r, r) * 1.6, Color(MOON, 0.18))
	draw_arc(moon, r * 1.45, 0.0, TAU, 48, Color(MOON, 0.06), 2.0)  # 달무리
	draw_circle(moon, r, MOON)
	LevelProps.moon_rabbit(self, moon, r, _t, MOON_SHADE)


## 먼 산 (시차 factor, 높이 비율). 꼭대기엔 몽글한 눈 모자와 달빛 테두리
func _far_mountain(size: Vector2, cam: Vector2, peak_y: float, width: float) -> PackedVector2Array:
	var cx := fposmod(size.x * 0.3 - cam.x * 0.03, size.x * 1.4) - size.x * 0.2
	var base := size.y * 0.78
	var pts := PackedVector2Array()
	var heights := PackedFloat32Array()
	var w := size.x * width * 3.0
	for k in 21:
		var u := k / 20.0
		var x := cx - w + u * w * 2.0
		var h := pow(1.0 - absf(u * 2.0 - 1.0), 1.4)
		var rough := sin(u * 23.0) * 6.0 + sin(u * 51.0) * 3.0
		pts.append(Vector2(x, base - h * (base - size.y * peak_y) + rough * h))
		heights.append(h)
	var ridge := pts.duplicate()
	pts.append(Vector2(cx + w, size.y))
	pts.append(Vector2(cx - w, size.y))
	draw_colored_polygon(pts, FAR_MOUNTAIN)
	# 눈 모자: 꼭대기 근처 능선 아래를 물결진 가로선까지 채운다
	var cap := PackedVector2Array()
	for k in 21:
		if heights[k] > 0.84:
			cap.append(ridge[k])
	if cap.size() >= 2:
		var cap_y := 0.0  # 아래 끝은 능선 점들(울퉁불퉁)보다 늘 아래 — 위로 올라오면 도형이 꼬인다
		for p in cap:
			cap_y = maxf(cap_y, p.y + 3.0)
		var x0 := cap[cap.size() - 1].x
		var x1 := cap[0].x
		for k in 13:  # 아래 끝은 둥글게 물결지게
			cap.append(Vector2(lerpf(x0, x1, k / 12.0), cap_y + 6.0 * absf(sin(k * PI / 3.0))))
		draw_colored_polygon(cap, Color(SNOW_CAP, 0.22))
	draw_polyline(ridge, Color(MOON, 0.1), 1.5)
	return pts


## 천 개의 도리이 길: 먼 산허리를 지그재그로 오르는 붉은 점들과 꼭대기 신사의 불빛
func _far_mountain_with_torii_path(size: Vector2, cam: Vector2) -> void:
	var pts := _far_mountain(size, cam, 0.34, 0.2)
	var peak := pts[10]
	var foot := Vector2(pts[3].x, size.y * 0.74)
	var turns := 5
	var prev := foot
	for k in turns:
		var t0 := float(k) / turns
		var t1 := float(k + 1) / turns
		var y0 := lerpf(foot.y, peak.y + 10.0, t0)
		var y1 := lerpf(foot.y, peak.y + 10.0, t1)
		var spread := (1.0 - t1) * 70.0 + 8.0
		var x1 := peak.x + (spread if k % 2 == 0 else -spread)
		var next := Vector2(x1, y1)
		var steps := 9
		for s in steps:
			var p := prev.lerp(next, float(s) / steps)
			var glow := 0.5 + 0.5 * sin(_t * 2.0 - (k * steps + s) * 0.5)
			draw_rect(Rect2(p.round(), Vector2(2, 2)), Color(TORII_GLOW, 0.35 + 0.35 * glow))
		prev = next
		if y0 < 0.0:
			break
	LevelProps.soft_blob(self, peak + Vector2(0, 6), Vector2(14, 14), Color(LANTERN, 0.3))
	draw_rect(Rect2(peak.x - 3, peak.y + 3, 6, 5), Color(LANTERN, 0.85))


## 떠 있는 섬: 찹쌀떡처럼 둥근 몸통(밑면은 둥근 덩이 셋), 몽글한 눈 모자, 밑을 받친 작은 구름,
## 줄에 매달린 혼불 구슬, 위에 작은 도리이(큰 섬)나 분홍 꽃 핀 동그란 나무(작은 섬). 천천히 오르내린다.
## 가장 큰 섬에서는 넋이 폭포처럼 떨어진다.
func _island(size: Vector2, cam: Vector2, data: Vector4, color: Color) -> void:
	var span := size.x * 1.5
	var seed := data.x * 17.0
	var x := fposmod(data.x * span - cam.x * data.w, span) - size.x * 0.25
	var y := data.y * size.y - cam.y * data.w * 0.5 + sin(_t * 0.5 + data.x * 9.0) * 4.0
	var w := data.z
	var far := color.v > ISLAND_NEAR.v + 0.02  # 먼 섬은 장식을 옅게
	var top := PackedVector2Array()
	for k in 13:  # 윗면: 살짝 볼록, 양끝은 둥글게 내려감
		var u := k / 12.0
		top.append(Vector2(x - w + u * w * 2.0, y - sin(u * PI) * w * 0.05 + pow(absf(u * 2.0 - 1.0), 6.0) * w * 0.08))
	var depth_at := func(u: float) -> float:  # 밑면 깊이: 가운데가 깊고 둥근 물결
		return w * 0.5 * pow(sin(u * PI), 0.7) * (0.85 + 0.15 * sin(u * PI * 3.0 + seed))
	var pts := top.duplicate()
	for k in 19:  # 밑면은 윗면 양끝(가장 처진 곳)보다 아래에서 시작해야 도형이 꼬이지 않는다
		var u := 1.0 - k / 18.0
		pts.append(Vector2(x - w + u * w * 2.0, y + w * 0.12 + depth_at.call(u)))
	draw_colored_polygon(pts, color)
	# 아래쪽 그늘: 밑면을 따라가는 띠 (밑면에서 깊이의 45% 위까지 한 번 더 어둡게)
	var inner := PackedVector2Array()
	for k in 13:
		var u := lerpf(0.1, 0.9, k / 12.0)
		inner.append(Vector2(x - w + u * w * 2.0, y + w * 0.12 + depth_at.call(u)))
	for k in 13:
		var u := lerpf(0.9, 0.1, k / 12.0)
		inner.append(Vector2(x - w + u * w * 2.0, y + w * 0.12 + depth_at.call(u) * 0.55))
	draw_colored_polygon(inner, color.darkened(0.25))
	# 몽글한 눈 모자: 윗면을 따라 아래 끝이 물결지는 띠
	var cap := top.duplicate()
	for k in 13:
		var u := 1.0 - k / 12.0
		var p: Vector2 = top[12 - k]
		cap.append(p + Vector2(0.0, w * 0.05 + w * 0.035 * absf(sin(u * PI * 6.0 + seed))))
	draw_colored_polygon(cap, SNOW_CAP.lerp(color, 0.45 if far else 0.3))  # 먼 섬은 하늘빛에 묻히게
	draw_polyline(top, SNOW_CAP.lerp(color, 0.2 if far else 0.0), 2.0)  # 달빛 받은 눈 윗면
	if w > 60.0:
		for k in 9:  # 섬 위 피안화 들판
			var fx := x - w * 0.7 + k * w * 0.17
			draw_rect(Rect2(roundf(fx), roundf(y - 3.0 + sin(k * 3.1) * 1.5), 2, 2), Color(TORII_GLOW, 0.65))
	# 밑동을 감싼 몽글몽글 구름 (섬 앞, 하늘 구름과 같은 보랏빛)
	_cloud(Vector2(x + w * 0.02, y + w * 0.62), w / 110.0,
		Color("3b3378") if far else Color("342c6e"), Color("6f66b0") if far else Color("6a5fae"))
	for k in 2:  # 구름 양옆으로 줄에 매달린 혼불 구슬
		var u := 0.18 + k * 0.64
		var rx := x - w + u * w * 2.0
		var hang: float = y + w * 0.1 + depth_at.call(u) - 1.0
		var length := 8.0 + w * 0.08 * (1 + k % 2)
		var sway := sin(_t * 0.8 + k + seed) * 2.0
		var orb := Vector2(rx + sway, hang + length)
		draw_line(Vector2(rx, hang), orb, color.lightened(0.15), 1.0)
		LevelProps.soft_blob(self, orb, Vector2(7, 7), Color(SOUL, 0.25))
		LevelProps.disc(self, orb, 2.2, Color(SOUL, 0.55 + 0.25 * sin(_t * 2.0 + k)))
	if w > 60.0:  # 큰 섬 위에는 작은 도리이와 불빛
		var tx := x - w * 0.2
		var dark := color.darkened(0.35)
		draw_rect(Rect2(tx - 9, y - 16, 2, 16), dark)
		draw_rect(Rect2(tx + 7, y - 16, 2, 16), dark)
		draw_rect(Rect2(tx - 13, y - 19, 26, 3), dark)
		draw_rect(Rect2(tx - 10, y - 13, 20, 2), dark)
		LevelProps.soft_blob(self, Vector2(x + w * 0.35, y - 4), Vector2(9, 9), Color(LANTERN, 0.3))
		draw_rect(Rect2(x + w * 0.35 - 2, y - 7, 4, 4), Color(LANTERN, 0.7))
	else:  # 작은 섬에는 분홍 꽃이 핀 동그란 나무 한 그루
		var bx := x + w * 0.1
		var dark := color.darkened(0.35)
		draw_line(Vector2(bx, y), Vector2(bx, y - 12), dark, 2.0)
		LevelProps.disc(self, Vector2(bx - 3, y - 15), 6.0, color.lightened(0.12))
		LevelProps.disc(self, Vector2(bx + 4, y - 17), 7.0, color.lightened(0.12))
		LevelProps.disc(self, Vector2(bx + 1, y - 22), 5.5, color.lightened(0.18))
		for k in 4:
			draw_rect(Rect2(roundf(bx - 5 + k * 3.5), roundf(y - 21 + (k % 2) * 5), 2, 2), Color(BLOSSOM, 0.6))
	if w >= 110.0:  # 넋 폭포: 섬 가장자리에서 넋이 실처럼 흘러내린다
		var fx := x + w * 0.62
		var fy := y + 2.0
		draw_polygon(PackedVector2Array([Vector2(fx - 3, fy), Vector2(fx + 3, fy), Vector2(fx + 7, fy + 170.0), Vector2(fx - 7, fy + 170.0)]),
			PackedColorArray([Color(SOUL, 0.35), Color(SOUL, 0.35), Color(SOUL, 0.0), Color(SOUL, 0.0)]))
		for k in 10:
			var fall := fposmod(_t * 0.4 + k * 0.1, 1.0)
			draw_rect(Rect2(roundf(fx + sin(k * 2.0) * 3.0), roundf(fy + fall * 170.0), 2, 2), Color(SOUL, 0.8 * (1.0 - fall)))


## 능선 (윗선에 은은한 달빛 테두리)
func _ridge(size: Vector2, cam: Vector2, factor: float, base: float, amp: float, color: Color, seed_shift: float) -> void:
	var pts := PackedVector2Array()
	var step := 24.0
	var ox := cam.x * factor
	var oy := -cam.y * factor * 0.5
	var x := 0.0
	while x <= size.x + step:
		var wx := (x + ox) / 180.0 + seed_shift
		var h := sin(wx) * 0.5 + sin(wx * 2.3 + 1.7) * 0.3 + sin(wx * 5.1 + 0.4) * 0.12
		pts.append(Vector2(x, size.y * base + oy - h * size.y * amp))
		x += step
	var ridge := pts.duplicate()
	pts.append(Vector2(size.x + step, size.y))
	pts.append(Vector2(0, size.y))
	draw_colored_polygon(pts, color)
	draw_polyline(ridge, color.lightened(0.14), 2.0)


## 흘러가는 안개 띠 (위아래가 흐린 띠 + 몽글몽글한 덩어리)
func _mist_band(size: Vector2, cam: Vector2, y_ratio: float, h_ratio: float, factor: float) -> void:
	var y := size.y * y_ratio - cam.y * factor
	var h := size.y * h_ratio
	var c := Color(0.62, 0.66, 1.0)
	draw_polygon(PackedVector2Array([Vector2(0, y - h), Vector2(size.x, y - h), Vector2(size.x, y), Vector2(0, y)]),
		PackedColorArray([Color(c, 0.0), Color(c, 0.0), Color(c, 0.07), Color(c, 0.07)]))
	draw_polygon(PackedVector2Array([Vector2(0, y), Vector2(size.x, y), Vector2(size.x, y + h), Vector2(0, y + h)]),
		PackedColorArray([Color(c, 0.07), Color(c, 0.07), Color(c, 0.0), Color(c, 0.0)]))
	var drift := _t * 12.0 - cam.x * factor
	for k in 7:
		var x := fposmod(k * 230.0 + drift * (0.6 + k * 0.08), size.x + 300.0) - 150.0
		var radius := 110.0 + k * 11.0
		LevelProps.soft_blob(self, Vector2(x, y + sin(k * 1.3) * h * 0.3), Vector2(radius, radius * 0.3), Color(c, 0.07))


## 먼 신사 실루엣 (도리이와 지붕), 창에 희미한 불빛
func _shrine_silhouettes(size: Vector2, cam: Vector2, base_y: float) -> void:
	var spacing := 640.0
	var shift := fposmod(-cam.x * 0.32, spacing)
	var i := -1
	while shift + i * spacing < size.x + spacing:
		var x := shift + i * spacing
		_far_torii(Vector2(x, base_y), 1.0)
		_far_roof(Vector2(x + 260, base_y + 10))
		i += 1


## 삼도천 theme: 지평선의 넓은 강, 달 그림자, 건너편 기슭
func _horizon_river(size: Vector2, cam: Vector2) -> void:
	var y := size.y * 0.7 - cam.y * 0.1
	draw_polygon(PackedVector2Array([Vector2(0, y), Vector2(size.x, y), Vector2(size.x, size.y), Vector2(0, size.y)]),
		PackedColorArray([Color("2c3270"), Color("2c3270"), Color("0c0a26"), Color("0c0a26")]))
	draw_rect(Rect2(0, y, size.x, 2), Color(SOUL, 0.25))
	var moon_x := size.x * 0.7 - cam.x * 0.01
	for k in 16:
		var w := (24.0 - k) * (0.6 + 0.4 * sin(_t * 2.5 + k * 1.1))
		draw_rect(Rect2(moon_x - w + sin(_t + k) * 4.0, y + 4 + k * 6, w * 2.0, 2), Color(MOON, 0.22 * (1.0 - k / 16.0)))
	# 건너편 기슭 (낮고 긴 띠)
	var bank := PackedVector2Array()
	var x := 0.0
	while x <= size.x + 24.0:
		var wx := (x + cam.x * 0.08) / 140.0
		bank.append(Vector2(x, y - 6.0 - (sin(wx) * 0.5 + 0.5) * 10.0 - sin(wx * 3.1) * 3.0))
		x += 24.0
	bank.append(Vector2(size.x + 24.0, y + 2.0))
	bank.append(Vector2(0, y + 2.0))
	draw_colored_polygon(bank, NEAR_RIDGE)
	# 등불 단 나룻배 (강을 천천히 건넌다)
	var bx := fposmod(_t * 9.0 - cam.x * 0.1, size.x + 200.0) - 100.0
	var by := y + 30.0 + sin(_t * 1.2) * 1.5
	draw_colored_polygon(PackedVector2Array([Vector2(bx - 30, by), Vector2(bx + 30, by), Vector2(bx + 22, by + 6), Vector2(bx - 24, by + 6)]), SILHOUETTE)
	draw_line(Vector2(bx + 6, by), Vector2(bx + 6, by - 22), SILHOUETTE, 2.0)  # 사공
	draw_rect(Rect2(bx + 3, by - 27, 6, 6), SILHOUETTE)
	draw_line(Vector2(bx + 10, by - 20), Vector2(bx + 26, by + 12), SILHOUETTE, 1.0)  # 삿대
	LevelProps.soft_blob(self, Vector2(bx - 18, by - 8), Vector2(14, 14), Color(LANTERN, 0.3))
	draw_rect(Rect2(bx - 20, by - 11, 4, 5), Color(LANTERN, 0.85))
	draw_rect(Rect2(bx - 19, by + 8, 2, 10), Color(LANTERN, 0.25))  # 물그림자


## 삼도천 theme 의 가까운 기슭: 갈대숲과 나루 말뚝
func _far_bank(size: Vector2, cam: Vector2, base_y: float) -> void:
	var spacing := 520.0
	var shift := fposmod(-cam.x * 0.32, spacing)
	var i := -1
	while shift + i * spacing < size.x + spacing:
		var x := shift + i * spacing
		for k in 9:  # 갈대
			var rx := x + k * 7.0
			var h := 26.0 + (k * 7) % 13
			var sway := sin(_t * 1.1 + k + x * 0.01) * 3.0
			draw_line(Vector2(rx, base_y), Vector2(rx + sway, base_y - h), SILHOUETTE, 2.0)
		for k in 4:  # 나루 말뚝
			draw_rect(Rect2(x + 200 + k * 26.0, base_y - 24 + (k % 2) * 6.0, 5, 30), SILHOUETTE)
		_far_torii(Vector2(x + 380, base_y), 0.8)
		i += 1


## 저승문 theme: 먼 산꼭대기의 거대한 문 (달을 등지고 선 실루엣), 하늘로 솟는 빛기둥,
## 산허리를 지그재그로 오르는 천 개의 도리이 불빛, 문으로 빨려 드는 넋들
func _great_gate(size: Vector2, cam: Vector2) -> void:
	var cx := size.x * 0.5 - cam.x * 0.02
	var base := size.y * 0.44 - cam.y * 0.02
	var h := size.y * 0.3
	var half := size.x * 0.08
	# 문이 선 먼 산
	var hill := PackedVector2Array()
	for k in 25:
		var u := k / 24.0
		var x := cx + (u * 2.0 - 1.0) * size.x * 0.62
		var d := absf(u * 2.0 - 1.0)
		var y := base + (0.0 if d < 0.16 else pow((d - 0.16) / 0.84, 1.3) * (size.y - base) * 0.9)
		hill.append(Vector2(x, y + sin(u * 31.0) * 3.0 * d))
	hill.append(Vector2(cx + size.x * 0.62, size.y))
	hill.append(Vector2(cx - size.x * 0.62, size.y))
	draw_colored_polygon(hill, FAR_MOUNTAIN)
	draw_polyline(hill.slice(0, 25), Color(SOUL, 0.12), 1.5)
	# 산허리를 오르는 도리이 불빛 (지그재그)
	var prev := Vector2(cx - size.x * 0.3, size.y * 0.8)
	for k in 6:
		var t := float(k + 1) / 6.0
		var next := Vector2(cx + (size.x * 0.22 * (1.0 - t)) * (1.0 if k % 2 == 0 else -1.0), lerpf(size.y * 0.8, base + 4.0, t))
		for s in 8:
			var p := prev.lerp(next, s / 8.0)
			var glow := 0.5 + 0.5 * sin(_t * 2.0 - (k * 8 + s) * 0.5)
			draw_rect(Rect2(p.round(), Vector2(2, 2)), Color(TORII_GLOW, 0.3 + 0.35 * glow))
		prev = next
	# 빛기둥
	draw_polygon(PackedVector2Array([Vector2(cx - half * 0.8, base), Vector2(cx + half * 0.8, base), Vector2(cx + half * 0.3, 0), Vector2(cx - half * 0.3, 0)]),
		PackedColorArray([Color(SOUL, 0.16), Color(SOUL, 0.16), Color(SOUL, 0.0), Color(SOUL, 0.0)]))
	draw_polygon(PackedVector2Array([Vector2(cx - half * 0.3, base), Vector2(cx + half * 0.3, base), Vector2(cx + half * 0.1, 0), Vector2(cx - half * 0.1, 0)]),
		PackedColorArray([Color(SOUL, 0.22), Color(SOUL, 0.22), Color(SOUL, 0.02), Color(SOUL, 0.02)]))
	# 문 안쪽 빛
	draw_polygon(PackedVector2Array([Vector2(cx - half, base), Vector2(cx + half, base), Vector2(cx + half, base - h * 0.78), Vector2(cx - half, base - h * 0.78)]),
		PackedColorArray([Color(SOUL, 0.3), Color(SOUL, 0.3), Color(SOUL, 0.05), Color(SOUL, 0.05)]))
	# 문: 안개에 잠긴 먼 도리이 (붉은 기가 도는 그늘색 + 빛 받은 테두리), 양끝이 들린 가사기
	var pillar_color := Color("1d1b44")
	var beam_color := Color("33193a")
	var rim := Color(SOUL, 0.35)
	var pillar := half * 0.13
	var top := base - h * 0.95
	for side in [-1.0, 1.0]:
		var px: float = cx + side * half - pillar * 0.5
		draw_rect(Rect2(px, top + h * 0.08, pillar, h * 0.87), pillar_color)
		draw_line(Vector2(px + (0.0 if side < 0.0 else pillar), top + h * 0.08), Vector2(px + (0.0 if side < 0.0 else pillar), base), rim, 1.0)
	draw_rect(Rect2(cx - half * 1.22, top + h * 0.3, half * 2.44, pillar * 0.55), beam_color)  # 누키
	draw_rect(Rect2(cx - pillar * 0.3, top + h * 0.1, pillar * 0.6, h * 0.2), beam_color)  # 가쿠즈카
	draw_rect(Rect2(cx - half * 0.18, top + h * 0.12, half * 0.36, h * 0.12), Color("4a2a3a"))  # 현판
	draw_rect(Rect2(cx - half * 1.32, top + h * 0.06, half * 2.64, pillar * 0.5), beam_color)  # 시마키
	draw_colored_polygon(PackedVector2Array([  # 가사기
		Vector2(cx - half * 1.62, top - h * 0.05), Vector2(cx - half * 1.42, top), Vector2(cx + half * 1.42, top),
		Vector2(cx + half * 1.62, top - h * 0.05), Vector2(cx + half * 1.5, top + h * 0.06), Vector2(cx - half * 1.5, top + h * 0.06)]), pillar_color)
	draw_polyline(PackedVector2Array([Vector2(cx - half * 1.62, top - h * 0.05), Vector2(cx - half * 1.42, top),
		Vector2(cx + half * 1.42, top), Vector2(cx + half * 1.62, top - h * 0.05)]), rim, 2.0)
	# 문으로 모여드는 넋들
	for i in 40:
		var k := fposmod(_t * 0.05 + i * 0.025, 1.0)
		var start := Vector2(fposmod(i * 97.0, size.x), size.y * (0.2 + fposmod(i * 0.37, 0.5)))
		var p := start.lerp(Vector2(cx, base - h * 0.4), k * k)
		draw_rect(Rect2(p.round(), Vector2(2, 2)), Color(SOUL, 0.7 * sin(k * PI)))


## 저승문 theme 의 앞쪽: 계단을 따라 늘어선 도리이 실루엣
func _torii_rows(size: Vector2, cam: Vector2, base_y: float) -> void:
	var spacing := 150.0
	var shift := fposmod(-cam.x * 0.32, spacing)
	var i := -1
	while shift + i * spacing < size.x + spacing:
		var x := shift + i * spacing
		var lift := fposmod(i * 37.0, 30.0)
		_far_torii(Vector2(x, base_y - lift), 0.7 + fposmod(i * 0.13, 0.3))
		i += 1


func _far_torii(p: Vector2, s: float) -> void:
	for side in [-1.0, 1.0]:
		draw_rect(Rect2(p.x + side * 22 * s - 3 * s, p.y - 60 * s, 6 * s, 60 * s), SILHOUETTE)
	draw_rect(Rect2(p.x - 28 * s, p.y - 50 * s, 56 * s, 4 * s), SILHOUETTE)
	draw_colored_polygon(PackedVector2Array([Vector2(p.x - 38 * s, p.y - 68 * s), Vector2(p.x + 38 * s, p.y - 68 * s),
		Vector2(p.x + 32 * s, p.y - 61 * s), Vector2(p.x - 32 * s, p.y - 61 * s)]), SILHOUETTE)


func _far_roof(p: Vector2) -> void:
	draw_rect(Rect2(p.x - 40, p.y - 40, 80, 40), SILHOUETTE)
	draw_colored_polygon(PackedVector2Array([Vector2(p.x - 64, p.y - 40), Vector2(p.x + 64, p.y - 40),
		Vector2(p.x + 30, p.y - 70), Vector2(p.x - 30, p.y - 70)]), SILHOUETTE)
	draw_colored_polygon(PackedVector2Array([Vector2(p.x - 70, p.y - 36), Vector2(p.x - 62, p.y - 44), Vector2(p.x - 50, p.y - 40)]), SILHOUETTE)
	draw_colored_polygon(PackedVector2Array([Vector2(p.x + 70, p.y - 36), Vector2(p.x + 62, p.y - 44), Vector2(p.x + 50, p.y - 40)]), SILHOUETTE)
	for k in 3:  # 창에 희미한 불빛
		draw_rect(Rect2(p.x - 26 + k * 20, p.y - 28, 6, 8), Color(LANTERN, 0.25 + 0.1 * sin(_t * 1.3 + k)))
