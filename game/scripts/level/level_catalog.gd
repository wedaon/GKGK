class_name LevelCatalog
extends RefCounted
## 레벨 순서와 이름표. 맵 그림은 levels/*.txt, 여기에는 순서·제목·구간 이름·배경 분위기만 둔다.
## areas: [시작 열, 구간 이름] — 체크포인트를 지나면 그 열이 속한 구간 이름이 뜬다.
## theme: 배경(ShrineBackdrop) 분위기 — "mountain"(산길) / "river"(삼도천) / "gate"(저승문)
## flowers: 윗면에 피안화가 피는 비율

const LEVELS: Array[Dictionary] = [
	{
		"file": "res://levels/level_01.txt",
		"chapter": "제1장",
		"title": "넋의 산길",
		"subtitle": "넋들이 등롱 불빛을 따라 오르는 밤",
		"theme": "mountain",
		"areas": [[0, "넋의 입구"], [36, "저격 언덕"], [63, "끊긴 다리"], [101, "윗마당"]],
		"flowers": 0.3,
	},
	{
		"file": "res://levels/level_02.txt",
		"chapter": "제2장",
		"title": "삼도천",
		"subtitle": "산 자와 죽은 자를 가르는 강",
		"theme": "river",
		"areas": [[0, "돌탑 강변"], [40, "나루터"], [79, "부서진 다리"], [122, "건너편 기슭"]],
		"flowers": 0.45,
	},
	{
		"file": "res://levels/level_03.txt",
		"chapter": "제3장",
		"title": "저승문",
		"subtitle": "하늘로 건너가는 마지막 문",
		"theme": "gate",
		"areas": [[0, "천 개의 도리이"], [52, "혼불 계단"], [86, "문 앞"]],
		"flowers": 0.18,
	},
]


static func count() -> int:
	return LEVELS.size()


static func get_level(index: int) -> Dictionary:
	return LEVELS[clampi(index, 0, LEVELS.size() - 1)]


## 열(col)이 속한 구간 이름
static func area_name(index: int, col: int) -> String:
	var name := ""
	for area: Array in get_level(index)["areas"]:
		if col >= int(area[0]):
			name = area[1]
	return name
