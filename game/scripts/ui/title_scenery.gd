class_name TitleScenery
extends Node2D
## 타이틀 앞쪽 풍경 (게임과 같은 픽셀 그림): 눈 덮인 돌 언덕, 붉은 도리이, 석등 둘, 피안화.
## 게임 화면과 같은 크기로 보이도록 scale 1.6 으로 둔다 (그림 1점 = 화면 3.2px).

## 땅 윗면 (이 노드 좌표, 화면 아래쪽)
@export var ground_y: float = 0.0
@export var width: float = 820.0
## 도리이·석등이 설 자리 (이 노드 좌표)
@export var torii_x: float = 612.0
@export var lantern_xs: PackedFloat32Array = PackedFloat32Array([470.0, 745.0])

var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var o := Vector2.ZERO
	# 땅: 눈 덮인 돌 (윗줄 밝게, 아래로 어둡게)
	var tiles := int(width / LevelProps.PX) + 2
	LevelProps.px(self, o, 0, 0, tiles, 2, LevelProps.STONE_H)
	LevelProps.px(self, o, 0, 2, tiles, 3, LevelProps.STONE_L)
	LevelProps.px(self, o, 0, 5, tiles, 6, LevelProps.STONE_M)
	LevelProps.px(self, o, 0, 11, tiles, 60, LevelProps.STONE_D)
	for k in tiles / 6:
		var x := k * 6 + LevelProps.hashi(k, 3) % 3
		LevelProps.px(self, o, x, 1 + LevelProps.hashi(k, 5) % 2, 2, 1, Color("dff3ff"))  # 눈 반짝
		LevelProps.px(self, o, x + 1, 7 + LevelProps.hashi(k, 9) % 4, 3, 1, LevelProps.STONE_L)
	# 도리이와 석등 (불빛은 살짝 숨 쉬듯)
	LevelProps.torii(self, Vector2(torii_x, 0), 3, 26, 70, 5)
	for fx: float in lantern_xs:
		var glow := 0.55 + 0.15 * sin(_t * 2.2 + fx)
		LevelProps.soft_blob(self, Vector2(fx, -40), Vector2(26, 26), Color(0.5, 0.9, 1.0, glow * 0.5))
		LevelProps.stone_lantern(self, Vector2(fx, 0))
	# 피안화 (흔들흔들)
	for k in 9:
		var x := 40.0 + k * 52.0 + float(LevelProps.hashi(k, 11) % 20)
		var sway := sin(_t * 1.6 + k) * 1.0
		_lily(Vector2(x, 0), sway)


func _lily(feet: Vector2, sway: float) -> void:
	var o := LevelProps.snap(feet)
	LevelProps.px(self, o, 0, -8, 1, 8, Color("3f7a5a"))  # 줄기
	var h := Vector2(o.x + roundf(sway) * LevelProps.PX, o.y)
	LevelProps.px(self, h, -2, -11, 5, 2, Color("e8344e"))
	LevelProps.px(self, h, -3, -12, 1, 1, Color("ff6a7e"))
	LevelProps.px(self, h, 3, -12, 1, 1, Color("ff6a7e"))
	LevelProps.px(self, h, -1, -13, 3, 2, Color("ff5068"))
	LevelProps.px(self, h, 0, -14, 1, 1, Color("ffd0d8"))
