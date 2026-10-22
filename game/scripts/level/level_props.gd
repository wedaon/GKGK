class_name LevelProps
extends RefCounted
## 레벨 소품 그림. 타일셋(16px 그림을 32px 칸에 2배로 그림)과 픽셀 크기를 맞추려고
## 그림 픽셀 1칸 = 월드 2px 격자에 찍는다. 좌표는 발 위치(칸 바닥 가운데) 기준이고 위쪽이 음수다.
## 모두 정적인 그림이라 AsciiLevel._draw 에서 한 번만 그린다 (움직이는 것은 LevelFlora / LevelLights).

const PX := 2.0

# 돌 (spirit 타일셋 팔레트와 같은 계열)
const INK := Color("07061a")
const STONE_D := Color("221d48")
const STONE_M := Color("3a3f78")
const STONE_L := Color("5f74b0")
const STONE_H := Color("9cc8e8")
# 나무 (달빛에 바랜 보랏빛 갈색)
const WOOD_D := Color("1c1222")
const WOOD_M := Color("3e2a36")
const WOOD_L := Color("6a4a52")
const WOOD_H := Color("8e6a6e")
# 도리이 주홍
const RED_D := Color("4a1024")
const RED_M := Color("8c1c34")
const RED_L := Color("c43246")
const RED_H := Color("e8606a")
const BEAM := Color("120c1c")
const BEAM_H := Color("2c2448")
const GOLD := Color("c9a45a")
# 금줄·종이
const ROPE := Color("7a6a58")
const ROPE_H := Color("b0a080")
const PAPER := Color("dfe8f4")
const PAPER_SHADE := Color("8e9ac0")
# 혼불
const FLAME := Color("7fe6ff")
const FLAME_CORE := Color("effdff")
# 체크포인트 초롱
const LANTERN_OFF := Color("4a5278")
const LANTERN_OFF_HI := Color("66709a")
const LANTERN_ON := Color("ffbf70")
const LANTERN_ON_HI := Color("fff0c8")
const LANTERN_RIB_ON := Color("b0582a")


static func snap(p: Vector2) -> Vector2:
	return (p / PX).round() * PX


## 그림 픽셀 단위 사각형 (o: 기준점, x/y/w/h: 그림 픽셀)
static func px(ci: CanvasItem, o: Vector2, x: float, y: float, w: float, h: float, c: Color) -> void:
	ci.draw_rect(Rect2(o.x + x * PX, o.y + y * PX, w * PX, h * PX), c)


## 지금 화면에 보이는 월드 사각형 (+ 여유). 움직이는 층이 화면 밖은 그리지 않으려고 쓴다.
static func view_rect(ci: CanvasItem, margin: float) -> Rect2:
	var vp := ci.get_viewport()
	if vp == null:
		return Rect2(-1e6, -1e6, 2e6, 2e6)
	var inv := vp.get_canvas_transform().affine_inverse()
	var size := vp.get_visible_rect().size
	var a := inv * Vector2.ZERO
	var b := inv * size
	return Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (b - a).abs()).grow(margin)


static var _soft: GradientTexture2D


## 가운데가 흰색이고 가장자리로 갈수록 투명해지는 둥근 그림 (안개·빛 번짐을 띠 없이 부드럽게)
static func soft_texture() -> GradientTexture2D:
	if _soft == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.set_color(1, Color(1, 1, 1, 0))
		gradient.add_point(0.45, Color(1, 1, 1, 0.45))
		_soft = GradientTexture2D.new()
		_soft.gradient = gradient
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 128
		_soft.height = 128
	return _soft


## 부드러운 빛/안개 덩어리 (center, 가로·세로 반지름, 색)
static func soft_blob(ci: CanvasItem, center: Vector2, radius: Vector2, color: Color) -> void:
	ci.draw_texture_rect(soft_texture(), Rect2(center - radius, radius * 2.0), false, color)


static var _disc: GradientTexture2D


## 테두리만 살짝 부드러운 꽉 찬 원 그림. draw_circle 은 원 하나에 삼각형 64개라
## 매 프레임 많이 그리는 구름·넋 불빛은 이 그림 한 장(삼각형 2개)으로 찍는다.
static func disc_texture() -> GradientTexture2D:
	if _disc == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.set_color(1, Color(1, 1, 1, 0))
		gradient.add_point(0.96, Color(1, 1, 1, 1))
		_disc = GradientTexture2D.new()
		_disc.gradient = gradient
		_disc.fill = GradientTexture2D.FILL_RADIAL
		_disc.fill_from = Vector2(0.5, 0.5)
		_disc.fill_to = Vector2(1.0, 0.5)
		_disc.width = 128
		_disc.height = 128
	return _disc


## 꽉 찬 원 (center, 반지름, 색) — draw_circle 대신 가볍게
static func disc(ci: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	ci.draw_texture_rect(disc_texture(), Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)


## 기울어진 타원 (center, 가로·세로 반지름, 기울기 rad)
static func ellipse(ci: CanvasItem, center: Vector2, radii: Vector2, angle: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for k in 20:
		var a := TAU * k / 20.0
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y).rotated(angle))
	ci.draw_colored_polygon(pts, color)


## 달 속 옥토끼: 두 발로 서서 절구에 떡방아를 찧는다 (t 초에 따라 절굿공이가 오르내림).
## c: 달 가운데, r: 달 반지름, color: 달보다 조금 짙은 색 (달의 무늬처럼 은은하게)
static func moon_rabbit(ci: CanvasItem, c: Vector2, r: float, t: float, color: Color) -> void:
	var m := c + Vector2(0.3, 0.36) * r  # 절구 (오른쪽 아래)
	ci.draw_colored_polygon(PackedVector2Array([m + Vector2(-0.19, -0.08) * r, m + Vector2(0.19, -0.08) * r,
		m + Vector2(0.12, 0.17) * r, m + Vector2(-0.12, 0.17) * r]), color)
	ci.draw_rect(Rect2(m + Vector2(-0.22, -0.13) * r, Vector2(0.44, 0.07) * r), color)  # 절구 테
	ellipse(ci, c + Vector2(-0.2, 0.2) * r, Vector2(0.17, 0.25) * r, 0.15, color)  # 몸
	ellipse(ci, c + Vector2(-0.14, 0.45) * r, Vector2(0.15, 0.05) * r, 0.0, color)  # 뒷발
	disc(ci, c + Vector2(-0.1, -0.1) * r, 0.135 * r, color)  # 머리
	ellipse(ci, c + Vector2(-0.19, -0.36) * r, Vector2(0.045, 0.17) * r, -0.3, color)  # 귀 둘 (뒤로 살짝 눕힘)
	ellipse(ci, c + Vector2(-0.08, -0.38) * r, Vector2(0.045, 0.17) * r, -0.12, color)
	disc(ci, c + Vector2(-0.37, 0.3) * r, 0.065 * r, color)  # 동그란 꼬리
	# 절굿공이: 아래 끝이 절구 위에서 오르내리고, 앞발이 가운데쯤을 쥔다
	var lift := pow(0.5 + 0.5 * sin(t * 2.2), 0.6)  # 0 찧음 … 1 들어 올림
	var bottom := m + Vector2(-0.02, -0.12 - 0.2 * lift) * r
	var top := bottom + Vector2(-0.16, -0.46) * r
	ci.draw_line(bottom, top, color, maxf(2.0, r * 0.06))
	ellipse(ci, bottom + Vector2(0.0, -0.03) * r, Vector2(0.06, 0.05) * r, 0.33, color)  # 공이 머리
	ci.draw_line(c + Vector2(-0.08, 0.08) * r, bottom.lerp(top, 0.5), color, maxf(2.0, r * 0.05))  # 앞발


## 칸마다 고정된 정수 (무늬가 매번 같게)
static func hashi(a: int, b: int) -> int:
	return posmod((a * 73856093) ^ (b * 19349663), 1000003)


# ───────────────────────────── 도리이 ─────────────────────────────

## 도리이. half: 기둥 가운데까지의 거리, height: 기둥 높이 (그림 px). 기둥 왼쪽은 달빛, 오른쪽은 그늘.
static func torii(ci: CanvasItem, feet: Vector2, seed: int = 0, half: int = 20, height: int = 56, pillar: int = 4) -> void:
	var o := snap(feet)
	var top := -height
	var beam_half := half + 13
	# 기둥
	for side: int in [-1, 1]:
		var x := half * side - floori(pillar * 0.5)
		px(ci, o, x, top + 2, pillar, height - 2, RED_M)
		px(ci, o, x, top + 2, 1, height - 2, RED_L)
		px(ci, o, x + pillar - 1, top + 2, 1, height - 2, RED_D)
		px(ci, o, x - 1, -4, pillar + 2, 4, BEAM)  # 검은 밑동
		px(ci, o, x - 1, -4, pillar + 2, 1, BEAM_H)
		for k in 4:  # 칠이 벗겨진 자국
			var h := hashi(seed * 7 + side, k) % (height - 12)
			px(ci, o, x + 1 + k % 2, top + 6 + h, 1, 2, RED_D)
	# 누키 (아래 가로보, 기둥을 뚫고 나옴)
	var nuki_y := top + 12
	px(ci, o, -half - 7, nuki_y, half * 2 + 14, 3, RED_M)
	px(ci, o, -half - 7, nuki_y, half * 2 + 14, 1, RED_L)
	px(ci, o, -half - 7, nuki_y + 2, half * 2 + 14, 1, RED_D)
	# 가쿠즈카(가운데 기둥) + 현판
	px(ci, o, -1, top + 3, 2, 9, RED_M)
	px(ci, o, -4, top + 4, 8, 7, GOLD)
	px(ci, o, -3, top + 5, 6, 5, BEAM)
	px(ci, o, -1, top + 6, 2, 3, GOLD.darkened(0.35))
	# 시마키
	px(ci, o, -beam_half + 2, top - 1, beam_half * 2 - 4, 3, RED_M)
	px(ci, o, -beam_half + 2, top - 1, beam_half * 2 - 4, 1, RED_L)
	# 가사기 (검은 지붕보, 양끝이 들림)
	px(ci, o, -beam_half, top - 5, beam_half * 2, 4, BEAM)
	px(ci, o, -beam_half, top - 5, beam_half * 2, 1, BEAM_H)
	px(ci, o, -beam_half - 3, top - 7, 4, 3, BEAM)
	px(ci, o, beam_half - 1, top - 7, 4, 3, BEAM)
	px(ci, o, -beam_half - 3, top - 7, 3, 1, BEAM_H)
	px(ci, o, beam_half, top - 7, 3, 1, BEAM_H)
	# 기둥 사이 금줄과 시데 종이
	shimenawa(ci, o, -half + 2, half - 2, nuki_y + 4, 3)


## 금줄: x0~x1 사이에 처진 새끼줄, 세 군데 지그재그 시데 종이
static func shimenawa(ci: CanvasItem, o: Vector2, x0: int, x1: int, y0: int, sag: int) -> void:
	var mid := (x0 + x1) * 0.5
	var half := maxf(1.0, (x1 - x0) * 0.5)
	for x in range(x0, x1):
		var t := (x + 0.5 - mid) / half
		var y := y0 + roundf(sag * (1.0 - t * t))
		px(ci, o, x, y, 1, 2, ROPE)
		if posmod(x, 3) == 0:
			px(ci, o, x, y, 1, 1, ROPE_H)
	for k in [-1, 0, 1]:
		var sx := roundf(mid + k * half * 0.55)
		var t2 := (sx + 0.5 - mid) / half
		var sy := y0 + roundf(sag * (1.0 - t2 * t2)) + 2
		px(ci, o, sx, sy, 2, 2, PAPER)
		px(ci, o, sx + 1, sy + 2, 2, 2, PAPER)
		px(ci, o, sx, sy + 4, 2, 2, PAPER_SHADE)
		px(ci, o, sx + 1, sy + 6, 2, 1, PAPER)


## 천 개의 도리이 (옆에서 본 터널 한 칸): 칸 가운데 기둥 + 칸 폭 전체의 지붕보. 이어 놓으면 터널이 된다.
static func tunnel_torii(ci: CanvasItem, feet: Vector2, col: int) -> void:
	var o := snap(feet)
	var lit := RED_L if col % 2 == 0 else RED_M
	px(ci, o, -2, -40, 4, 40, RED_M)
	px(ci, o, -2, -40, 1, 40, lit)
	px(ci, o, 1, -40, 1, 40, RED_D)
	px(ci, o, -3, -3, 6, 3, BEAM)
	px(ci, o, -8, -46, 16, 3, BEAM)
	px(ci, o, -8, -46, 16, 1, BEAM_H)
	px(ci, o, -8, -43, 16, 2, RED_M)
	px(ci, o, -8, -43, 16, 1, RED_L)
	px(ci, o, -8, -33, 16, 2, RED_M)
	px(ci, o, -8, -33, 16, 1, RED_L)
	if col % 3 == 0:  # 기둥에 붙은 봉납 글씨
		px(ci, o, -1, -28, 1, 6, BEAM)


# ───────────────────────────── 등 ─────────────────────────────

## 석등: 창 안에 푸른 혼불 (빛 번짐은 LevelLights)
static func stone_lantern(ci: CanvasItem, feet: Vector2) -> void:
	var o := snap(feet)
	px(ci, o, -6, -2, 12, 2, STONE_D)
	px(ci, o, -6, -2, 12, 1, STONE_M)
	px(ci, o, -4, -4, 8, 2, STONE_D)
	px(ci, o, -4, -4, 8, 1, STONE_M)
	px(ci, o, -2, -14, 4, 10, STONE_M)  # 기둥
	px(ci, o, -2, -14, 1, 10, STONE_L)
	px(ci, o, 1, -14, 1, 10, STONE_D)
	px(ci, o, -5, -16, 10, 2, STONE_D)  # 중대
	px(ci, o, -5, -16, 10, 1, STONE_L)
	px(ci, o, -4, -23, 8, 7, STONE_M)  # 화대
	px(ci, o, -4, -23, 1, 7, STONE_L)
	px(ci, o, 3, -23, 1, 7, STONE_D)
	px(ci, o, -2, -21, 4, 4, FLAME)  # 창 속 혼불
	px(ci, o, -1, -20, 2, 2, FLAME_CORE)
	px(ci, o, -7, -25, 14, 2, STONE_D)  # 갓
	px(ci, o, -6, -26, 12, 1, STONE_M)
	px(ci, o, -4, -27, 8, 1, STONE_L)
	px(ci, o, -8, -26, 1, 1, STONE_D)  # 들린 귀퉁이
	px(ci, o, 7, -26, 1, 1, STONE_D)
	px(ci, o, -1, -30, 2, 3, STONE_M)  # 보주
	px(ci, o, -1, -30, 1, 1, STONE_H)


## 체크포인트 석등: 기둥에 금줄(새끼줄 + 흰 종이 시데)을 두른 조금 큰 석등. 처음엔 창이 어둡고,
## 여우비가 지나가면 혼불이 켜져 따뜻한 주황빛이 난다 (풀린 넋들이 이 불을 따라 하늘로 올라간다).
static func checkpoint(ci: CanvasItem, feet: Vector2, active: bool) -> void:
	var o := snap(feet)
	px(ci, o, -7, -3, 14, 3, STONE_D)  # 받침
	px(ci, o, -7, -3, 14, 1, STONE_M)
	px(ci, o, -5, -5, 10, 2, STONE_M)
	px(ci, o, -5, -5, 10, 1, STONE_L)
	px(ci, o, -2, -18, 4, 13, STONE_M)  # 기둥
	px(ci, o, -2, -18, 1, 13, STONE_L)
	px(ci, o, 1, -18, 1, 13, STONE_D)
	px(ci, o, -4, -13, 8, 2, ROPE)  # 금줄
	px(ci, o, -4, -13, 8, 1, ROPE_H)
	for sx: int in [-3, 2]:  # 시데 (지그재그 흰 종이)
		px(ci, o, sx, -11, 1, 1, PAPER)
		px(ci, o, sx + 1, -10, 1, 1, PAPER)
		px(ci, o, sx, -9, 1, 1, PAPER)
		px(ci, o, sx + 1, -8, 1, 1, PAPER_SHADE)
	px(ci, o, -5, -20, 10, 2, STONE_D)  # 중대
	px(ci, o, -5, -20, 10, 1, STONE_L)
	px(ci, o, -5, -28, 10, 8, STONE_M)  # 화대
	px(ci, o, -5, -28, 1, 8, STONE_L)
	px(ci, o, 4, -28, 1, 8, STONE_D)
	if active:  # 창: 켜지면 혼불이 주황빛으로
		px(ci, o, -3, -26, 6, 5, LANTERN_ON)
		px(ci, o, -2, -25, 4, 3, LANTERN_ON_HI)
		px(ci, o, -1, -24, 2, 2, Color.WHITE)
	else:
		px(ci, o, -3, -26, 6, 5, Color("141232"))
		px(ci, o, -1, -22, 2, 1, Color("3a3168"))  # 꺼진 불씨
	px(ci, o, -1, -26, 2, 5, STONE_D if not active else Color(STONE_D, 0.55))  # 창살
	px(ci, o, -7, -30, 14, 2, STONE_D)  # 갓
	px(ci, o, -6, -31, 12, 1, STONE_M)
	px(ci, o, -4, -32, 8, 1, STONE_L)
	px(ci, o, -8, -31, 1, 1, STONE_D)  # 들린 귀퉁이
	px(ci, o, 7, -31, 1, 1, STONE_D)
	px(ci, o, -1, -35, 2, 3, STONE_M)  # 보주
	px(ci, o, -1, -35, 1, 1, STONE_H)


## 체크포인트 석등 창 가운데 (빛 번짐 · 넋이 올라가는 자리)
static func checkpoint_light(feet: Vector2) -> Vector2:
	return snap(feet) + Vector2(0, -23.5) * PX


# ───────────────────────────── 넋의 강변 소품 ─────────────────────────────

## 지장보살: 붉은 턱받이와 모자 (바람개비는 LevelFlora 가 돌린다)
static func jizo(ci: CanvasItem, feet: Vector2) -> void:
	var o := snap(feet)
	px(ci, o, -5, -2, 10, 2, STONE_D)
	px(ci, o, -5, -2, 10, 1, STONE_M)
	px(ci, o, -3, -10, 6, 1, STONE_M)  # 몸
	px(ci, o, -4, -9, 8, 7, STONE_M)
	px(ci, o, -4, -9, 1, 7, STONE_L)
	px(ci, o, 3, -9, 1, 7, STONE_D)
	px(ci, o, -1, -5, 2, 2, STONE_H)  # 합장한 손
	px(ci, o, -4, -10, 8, 1, RED_M)  # 턱받이
	px(ci, o, -3, -9, 6, 1, RED_M)
	px(ci, o, -2, -8, 4, 1, RED_M)
	px(ci, o, -1, -7, 2, 1, RED_D)
	px(ci, o, -4, -10, 3, 1, RED_L)
	px(ci, o, -2, -16, 4, 1, STONE_M)  # 머리
	px(ci, o, -3, -15, 6, 5, STONE_M)
	px(ci, o, -3, -15, 1, 4, STONE_L)
	px(ci, o, 2, -14, 1, 4, STONE_D)
	px(ci, o, -2, -13, 1, 1, STONE_D)  # 감은 눈
	px(ci, o, 1, -13, 1, 1, STONE_D)
	px(ci, o, -3, -17, 6, 2, RED_M)  # 모자
	px(ci, o, -2, -18, 4, 1, RED_M)
	px(ci, o, -3, -17, 2, 1, RED_L)


## 돌탑: 넋의 강변에 쌓인 작은 돌무더기 2~3개
static func stone_stacks(ci: CanvasItem, feet: Vector2, seed: int) -> void:
	var o := snap(feet)
	var bases := [-5, 1, 6]
	var count := 2 + hashi(seed, 1) % 2
	for i in count:
		var n := 3 + hashi(seed, i + 7) % 4
		var x: int = bases[i]
		var y := 0
		for k in n:
			var w := maxi(2, 6 - k - (hashi(seed + i, k) % 2))
			var dx := hashi(seed * 3 + i, k + 11) % 3 - 1
			var left := x + dx - floori(w * 0.5)
			px(ci, o, left, y - 2, w, 2, STONE_M)
			px(ci, o, left, y - 2, w, 1, STONE_L if k < n - 1 else STONE_H)
			px(ci, o, left, y - 1, 1, 1, STONE_D)
			px(ci, o, left + w - 1, y - 1, 1, 1, STONE_D)
			y -= 2


## 무덤: 작은 묘석 + 소토바(위가 오륜 모양으로 파인 나무 판) 몇 장
static func graves(ci: CanvasItem, feet: Vector2, seed: int) -> void:
	var o := snap(feet)
	px(ci, o, -7, -8, 6, 8, STONE_M)
	px(ci, o, -7, -8, 6, 1, STONE_H)
	px(ci, o, -7, -8, 1, 8, STONE_L)
	px(ci, o, -2, -8, 1, 8, STONE_D)
	px(ci, o, -6, -6, 1, 3, STONE_D)  # 새긴 글자
	px(ci, o, -8, -1, 8, 1, STONE_D)
	for i in 4:
		var h := 13 + hashi(seed, i) % 9
		var x := -1 + i * 2 + (1 if i > 1 else 0)
		var lean := hashi(seed + 5, i) % 3 - 1
		var plank := WOOD_H if i % 2 == 0 else Color("7a6470")
		for seg in 3:  # 세 마디로 나눠 살짝 기울임
			var y0 := -h + floori(seg * h / 3.0)
			var shift := roundf(lean * (2 - seg) * 0.5)
			px(ci, o, x + shift, y0, 2, ceili(h / 3.0) + 1, plank)
		var top_shift := roundf(lean)
		px(ci, o, x + top_shift, -h - 1, 1, 1, plank)  # 뾰족한 끝
		px(ci, o, x + top_shift, -h + 2, 2, 1, WOOD_D)  # 오륜 마디
		px(ci, o, x + top_shift, -h + 5, 2, 1, WOOD_D)
		px(ci, o, x + roundf(lean * 0.5), -h + 8, 1, 3, WOOD_D)  # 먹 글씨


## 작은 사당(호코라): 지붕 있는 돌 상자, 안에 혼불
static func hokora(ci: CanvasItem, feet: Vector2) -> void:
	var o := snap(feet)
	px(ci, o, -6, -3, 12, 3, STONE_D)
	px(ci, o, -6, -3, 12, 1, STONE_M)
	px(ci, o, -5, -11, 10, 8, WOOD_M)
	px(ci, o, -5, -11, 1, 8, WOOD_L)
	px(ci, o, -2, -9, 4, 5, INK)
	px(ci, o, -1, -8, 2, 2, FLAME)
	px(ci, o, -8, -13, 16, 2, BEAM)
	px(ci, o, -6, -15, 12, 2, BEAM)
	px(ci, o, -6, -15, 12, 1, BEAM_H)
	px(ci, o, -9, -12, 1, 1, BEAM)
	px(ci, o, 8, -12, 1, 1, BEAM)
	px(ci, o, -5, -11, 10, 1, ROPE)  # 처마 밑 금줄
	px(ci, o, -3, -10, 1, 2, PAPER)
	px(ci, o, 2, -10, 1, 2, PAPER)


# ───────────────────────────── 다리 ─────────────────────────────

## 다리 끝 모양: 바위에 걸침 / 부서짐(건너편에 다리가 이어지다 끊긴 곳) / 그냥 끝남(나루터 끝)
const END_ANCHOR := 0
const END_BROKEN := 1
const END_FREE := 2


## 나무다리 한 줄 (x0~x1 월드, 칸 윗면 top). 부서진 쪽은 판자가 들쭉날쭉하고 밧줄이 늘어진다.
## 초롱 빛 번짐은 LevelLights 가 bridge_lamps() 위치에 그린다.
static func bridge_run(ci: CanvasItem, x0: float, x1: float, top: float, left_end: int, right_end: int, seed: int) -> void:
	var o := snap(Vector2(x0, top))
	var units := int(round((x1 - x0) / PX))
	var broken_left := left_end == END_BROKEN
	var broken_right := right_end == END_BROKEN
	var lead := -3 if left_end == END_ANCHOR else 0   # 바위에 걸친 쪽은 절벽 안쪽으로 조금 물려 놓는다
	var tail := units + 3 if right_end == END_ANCHOR else units
	# 아래 가로대와 X 버팀목 (사이로 배경이 보임)
	for u in range(0, units, 16):
		px(ci, o, u, 5, 16, 2, WOOD_D)
		for k in 7:
			px(ci, o, u + 1 + k * 2, 7 + k, 2, 1, WOOD_D)
			px(ci, o, u + 13 - k * 2, 7 + k, 2, 1, WOOD_D)
	# 상판 (세 줄 판자, 4칸마다 이음매)
	for row in 3:
		var a := lead
		var b := tail
		if broken_left:
			a += [3, 0, 2][row]
		if broken_right:
			b -= [2, 4, 0][row]
		var c: Color = [WOOD_H, WOOD_L, WOOD_M][row]
		px(ci, o, a, row, b - a, 1, c)
	for u in range(lead + 2, tail - 1, 4):
		px(ci, o, u, 1, 1, 2, WOOD_D)
	px(ci, o, lead, 3, tail - lead, 2, WOOD_D)
	if broken_right:  # 부러진 판자 조각이 아래로 처짐
		px(ci, o, units - 1, 3, 2, 1, WOOD_L)
		px(ci, o, units, 4, 2, 1, WOOD_L)
		px(ci, o, units + 1, 5, 1, 2, WOOD_M)
	if broken_left:
		px(ci, o, -1, 3, 2, 1, WOOD_L)
		px(ci, o, -2, 4, 2, 1, WOOD_L)
		px(ci, o, -2, 5, 1, 2, WOOD_M)
	if right_end == END_FREE:  # 나루터 끝: 마구리 판
		px(ci, o, units - 1, 0, 1, 5, WOOD_D)
	if left_end == END_FREE:
		px(ci, o, 0, 0, 1, 5, WOOD_D)
	# 난간 기둥과 밧줄
	var posts := _bridge_posts(units, left_end, right_end)
	for p in posts:
		px(ci, o, p, -12, 2, 12, WOOD_M)
		px(ci, o, p, -12, 1, 12, WOOD_L)
		px(ci, o, p - 1, -13, 4, 1, WOOD_D)
	for i in posts.size() - 1:
		var a := posts[i] + 1
		var b := posts[i + 1] + 1
		for x in range(a, b):
			var t := (x - (a + b) * 0.5) / maxf(1.0, (b - a) * 0.5)
			px(ci, o, x, -10 + roundf(3.0 * (1.0 - t * t)), 1, 1, ROPE)
	# 부서진 끝: 밧줄이 끊겨 아래로 늘어진다
	if broken_right:
		for k in 10:
			px(ci, o, posts[-1] + 2 + (1 if k > 4 else 0), -10 + k * 2, 1, 2, ROPE)
	if broken_left:
		for k in 10:
			px(ci, o, posts[0] - 1 - (1 if k > 4 else 0), -10 + k * 2, 1, 2, ROPE)
	# 기둥 몇 개에 초롱
	for lx in _bridge_lamp_units(posts, left_end, seed):
		px(ci, o, lx, -12, 1, 2, ROPE)
		px(ci, o, lx - 1, -10, 3, 1, BEAM)
		px(ci, o, lx - 1, -9, 3, 3, LANTERN_ON)
		px(ci, o, lx - 1, -9, 1, 3, LANTERN_ON_HI)
		px(ci, o, lx - 1, -6, 3, 1, BEAM)


## 다리 초롱의 월드 위치 (빛 번짐용 — bridge_run 과 같은 규칙)
static func bridge_lamps(x0: float, x1: float, top: float, left_end: int, right_end: int, seed: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var o := snap(Vector2(x0, top))
	var units := int(round((x1 - x0) / PX))
	for lx in _bridge_lamp_units(_bridge_posts(units, left_end, right_end), left_end, seed):
		out.append(o + Vector2(lx + 0.5, -7.5) * PX)
	return out


static func _bridge_posts(units: int, left_end: int, right_end: int) -> Array[int]:
	var posts: Array[int] = []
	var u := 1 if left_end == END_BROKEN else 0
	while u < units - 2:
		posts.append(u)
		u += 24
	var last := units - 2
	if posts.is_empty() or last - posts[-1] > 8 or (right_end == END_FREE and last - posts[-1] > 2):
		posts.append(last)
	return posts


static func _bridge_lamp_units(posts: Array[int], left_end: int, seed: int) -> Array[int]:
	var out: Array[int] = []
	for i in posts.size():
		if hashi(seed, posts[i]) % 3 == 0 or (i == 0 and left_end != END_BROKEN):
			out.append(posts[i] + 3)
	return out


# ───────────────────────────── 나루터 ─────────────────────────────

## 묶여 있는 빈 나룻배 (사공이 숨어 버려 아무도 없다). feet = 물 위 배 가운데. 이물(왼쪽)에서 기둥까지 밧줄을 맨다.
## rope_x: 밧줄을 맬 기둥 면 (feet 기준 월드 x, 0 이면 밧줄 없음). 배 아랫부분은 앞쪽 강물 층이 덮는다.
static func ferry_boat(ci: CanvasItem, feet: Vector2, rope_x: float = 0.0) -> void:
	var o := snap(feet)
	px(ci, o, -17, 0, 34, 3, WOOD_D)  # 물속 바닥
	px(ci, o, -19, -4, 38, 4, WOOD_M)  # 뱃전
	px(ci, o, -19, -2, 38, 1, WOOD_D)  # 판자 이음
	px(ci, o, -19, -4, 38, 1, WOOD_L)
	px(ci, o, -18, -6, 36, 1, WOOD_D)  # 건너편 뱃전 안쪽
	px(ci, o, -20, -5, 40, 1, WOOD_H)  # 테두리
	px(ci, o, -22, -6, 3, 1, WOOD_L)  # 이물 (들린 뱃머리)
	px(ci, o, -23, -7, 2, 1, WOOD_L)
	px(ci, o, -24, -8, 2, 1, WOOD_H)
	px(ci, o, -21, -5, 2, 2, WOOD_M)
	px(ci, o, 19, -7, 2, 3, WOOD_M)  # 고물
	px(ci, o, 19, -7, 2, 1, WOOD_L)
	px(ci, o, 16, -21, 1, 16, WOOD_M)  # 등 걸이
	px(ci, o, 16, -21, 4, 1, WOOD_M)
	px(ci, o, 19, -20, 1, 1, ROPE)
	px(ci, o, 18, -19, 3, 1, BEAM)  # 꺼진 초롱
	px(ci, o, 18, -18, 3, 4, LANTERN_OFF)
	px(ci, o, 18, -17, 1, 2, LANTERN_OFF_HI)
	px(ci, o, 18, -14, 3, 1, BEAM)
	px(ci, o, 19, -13, 1, 2, RED_M)
	if rope_x < 0.0:  # 이물에서 기둥까지 처진 밧줄
		var a := Vector2(-24, -8)
		var b := Vector2(rope_x / PX, -12)
		var steps := int(absf(b.x - a.x))
		for i in steps + 1:
			var k := float(i) / maxf(steps, 1)
			px(ci, o, roundf(lerpf(a.x, b.x, k)), roundf(lerpf(a.y, b.y, k) + sin(k * PI) * 4.0), 1, 1, ROPE_H if i % 4 == 0 else ROPE)
		px(ci, o, roundf(b.x) - 1, -13, 2, 3, ROPE)  # 기둥에 감은 매듭


# ───────────────────────────── 저승문 (다음 장으로 가는 출구) ─────────────────────────────

## 커다란 도리이. 문 안쪽의 빛 장막은 LevelLights 가 그린다.
static func exit_gate(ci: CanvasItem, feet: Vector2) -> void:
	var o := snap(feet)
	# 돌계단 받침
	px(ci, o, -36, -3, 72, 3, STONE_D)
	px(ci, o, -36, -3, 72, 1, STONE_L)
	px(ci, o, -30, -5, 60, 2, STONE_M)
	px(ci, o, -30, -5, 60, 1, STONE_H)
	torii(ci, feet + Vector2(0, -5 * PX), 99, 28, 78, 6)
	# 문 양옆 석등
	stone_lantern(ci, feet + Vector2(-44 * PX, 0))
	stone_lantern(ci, feet + Vector2(44 * PX, 0))
