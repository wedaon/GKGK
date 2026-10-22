class_name SoulArt
extends RefCounted
## 넋 그림: Gemini 시안(spirit-sniper/assets-src/souls)을 spirit-sniper/tools/soul-sprites.js 로 잘라 줄인 것.
## 할머니 넋 · 아이 넋(바람개비를 든 것 / 바람개비 머리를 지운 것 — 고친 바람개비는 코드가 돌린다) · 떠도는 넋 · 넋 불빛 4색.
## 그림 1점 = 월드 0.5px (여우비와 같은 배율), 부드러운 필터로 그린다. 그림은 오른쪽을 본다.
## 기준점: 사람 모양 넋은 꼬리 끝(아래 가운데), 넋 불빛은 동그란 몸 가운데 (souls.json 과 같은 값).

const DIR := "res://assets/sprites/souls/"
## 월드 px / 그림 점
const SCALE := 0.5
const ANCHORS := {
	&"grandma": Vector2(27, 81), &"child": Vector2(25, 63), &"child_hand": Vector2(25, 63), &"wanderer": Vector2(23, 93),
	&"light_cyan": Vector2(11.5, 20.5), &"light_pink": Vector2(11.5, 20.5), &"light_yellow": Vector2(11.5, 20.5),
	&"light_peach": Vector2(12.5, 19.5),
}
## 아이 넋 바람개비 축 (child_hand 그림 좌표)과 날개 길이 (그림 점)
const PINWHEEL_HUB := Vector2(39.1, 25.9)
const PINWHEEL_RADIUS := 8.9
## 넋 불빛 색 (번호 = 그림)과 그 빛 번짐 색
const LIGHTS: Array[StringName] = [&"light_cyan", &"light_pink", &"light_yellow", &"light_peach"]
const LIGHT_GLOW: Array[Color] = [Color("bff4ff"), Color("ffd0ea"), Color("fff3b8"), Color("ffc8b4")]

static var _textures := {}


static func texture(id: StringName) -> Texture2D:
	if not _textures.has(id):
		_textures[id] = load(DIR + String(id) + ".png") as Texture2D
	return _textures[id]


## id 그림의 기준점이 at 에 오도록 그린다. flip 이면 좌우를 뒤집는다 (왼쪽을 봄). 그린 뒤 그리기 변환은 원래대로.
static func draw(ci: CanvasItem, id: StringName, at: Vector2, scale: float = 1.0, flip: bool = false,
		modulate: Color = Color.WHITE, rotation: float = 0.0) -> void:
	var tex := texture(id)
	if tex == null:
		return
	var s := SCALE * scale
	ci.draw_set_transform(at, rotation, Vector2(-s if flip else s, s))
	ci.draw_texture(tex, -(ANCHORS.get(id, Vector2.ZERO) as Vector2), modulate)
	ci.draw_set_transform(Vector2.ZERO)


## 그림 키 (월드 px)
static func height(id: StringName) -> float:
	return (ANCHORS.get(id, Vector2.ZERO) as Vector2).y * SCALE
