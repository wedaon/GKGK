class_name EnemyKinds
extends RefCounted
## 적 종류표: 저승길에서 넋을 노리는 것들. 그림은 assets/sprites/enemies/<종류>/{idle,walk,attack,death}.png
## (spirit-sniper/tools/enemy-px.js 가 만든 픽셀 스트립, 오른쪽을 봄, 정사각형 칸, 그림 1px = 월드 2px).
## 움직임(순찰 → 추격 → 예비 동작 → 공격)은 모든 종류가 Enemy 의 같은 규칙을 쓰고, 여기서는 모습·크기만 다르다.
##   cell: 칸 크기(그림 px)   half: 충돌체 반 크기(월드 px)   body_x: 몸 가운데 x(그림 px, 좌우 뒤집기 축)
##   foot_y: 바닥에 닿는 그림 y(이 줄이 충돌체 바닥)   lift: 그림을 띄우는 높이(월드 px, 떠다니는 적)
##   glow: 몸에서 새는 빛 (색, 위치는 그림 px, 반지름은 월드 px)   letter: 맵 글자

const PIXEL_SCALE := 2.0
const FOLDER := "res://assets/sprites/enemies"

const KINDS := {
	&"lantern": {"name": "초롱 요괴", "letter": "E", "cell": 32, "half": Vector2(11, 15), "body_x": 15, "foot_y": 30, "lift": 0.0,
		"glow": Color(1.0, 0.62, 0.25), "glow_at": Vector2(15, 20), "glow_radius": 30.0},
	&"gaki": {"name": "아귀", "letter": "A", "cell": 32, "half": Vector2(12, 15), "body_x": 15, "foot_y": 32, "lift": 0.0},
	&"oxhead": {"name": "우두 옥졸", "letter": "O", "cell": 48, "half": Vector2(14, 38), "body_x": 21, "foot_y": 48, "lift": 0.0},
	&"tengu": {"name": "까마귀 텐구", "letter": "K", "cell": 40, "half": Vector2(12, 20), "body_x": 18, "foot_y": 38, "lift": 6.0},
	&"skull": {"name": "업화 해골", "letter": "F", "cell": 32, "half": Vector2(10, 18), "body_x": 17, "foot_y": 31, "lift": 0.0,
		"glow": Color(1.0, 0.3, 0.6), "glow_at": Vector2(15, 13), "glow_radius": 34.0},
}


static func has(kind: StringName) -> bool:
	return KINDS.has(kind)


static func info(kind: StringName) -> Dictionary:
	return KINDS.get(kind, KINDS[&"lantern"])


static func half_size(kind: StringName) -> Vector2:
	return info(kind)["half"]


## 맵 글자 → 종류 (적 글자가 아니면 빈 이름)
static func from_letter(letter: String) -> StringName:
	for kind in KINDS:
		if KINDS[kind]["letter"] == letter:
			return kind
	return &""


static func letters() -> String:
	var out := ""
	for kind in KINDS:
		out += KINDS[kind]["letter"]
	return out


## 스프라이트 위치 (Visual 안쪽 좌표 = 그림 px): 몸 가운데가 x 0, foot_y 줄이 충돌체 바닥(− lift)에 오게
static func sprite_offset(kind: StringName) -> Vector2:
	var k := info(kind)
	var cell: float = k["cell"]
	var half: Vector2 = k["half"]
	return Vector2(cell * 0.5 - float(k["body_x"]), (half.y - float(k["lift"])) / PIXEL_SCALE - float(k["foot_y"]) + cell * 0.5)


## 그림 px 위치 → 적 노드 기준 월드 위치 (오른쪽을 볼 때)
static func art_to_local(kind: StringName, art: Vector2) -> Vector2:
	var cell: float = info(kind)["cell"]
	return (sprite_offset(kind) + art + Vector2(0.5, 0.5) - Vector2(cell, cell) * 0.5) * PIXEL_SCALE
