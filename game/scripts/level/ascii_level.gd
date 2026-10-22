class_name AsciiLevel
extends Node2D
## ASCII 맵으로 지형(StaticBody2D), 적, 체크포인트, 출구를 생성한다 — 텍스트만으로 레벨을 편집하기 위함.
## 범례 (앞 격자):
##   '#' 바위 벽/바닥   '=' 나무다리(충돌은 벽과 같음)   '.' 빈 공간   '~' 강물(빈 공간, 빠지면 구덩이)
##   'P' 플레이어 시작점(발 위치)   'C' 체크포인트(석등 — 지나가면 불이 켜진다)   'X' 장 끝 문 = 다음 장으로 가는 출구 (마지막 장은 저승문)
##   'N' 이야기 속 인물이 서는 자리 (누가 서는지는 LevelCatalog 의 "npcs" 순서, 세우는 건 StoryDirector)
##   적 (EnemyKinds): 'E' 초롱 요괴  'A' 아귀  'O' 우두 옥졸  'K' 까마귀 텐구  'F' 업화 해골
##   장식(충돌 없음, 그 칸 바닥에 선다): 'T' 도리이  'I' 천 개의 도리이(터널 한 칸)  'L' 석등  'J' 지장보살
##                                      'S' 돌탑  'G' 무덤  'H' 작은 사당  'Y' 떠도는 넋  'B' 묶여 있는 빈 나룻배(칸 바닥 = 물 위)
## 맵 파일에 '---' 줄이 있으면 그 아래는 뒤 격자: '%' 뒷벽(배경 바위), '.' 없음. 크기는 앞 격자와 같아야 한다.
## 가로로 이어진 벽/다리 칸은 하나의 사각형 충돌체로 병합해 충돌체 수를 줄인다.
## 플레이어가 리스폰하면(GameEvents.player_respawned) 모든 적을 되살린다 — 1HP 방 리셋.
## 맨 윗줄이 통째로 벽이면 보이지 않는 천장으로 보고, 그림은 양옆 벽이 하늘로 계속 이어지게 그린다.
## 맵 아래쪽도 마지막 줄이 계속되는 것처럼 그린다 (카메라가 맵 밖을 조금 보여 주므로).

# 코드로 그리는 지형 (타일셋이 없을 때)
const STONE := Color("1c1824")
const STONE_LIGHT := Color("262130")
const MORTAR := Color("131017")
const EDGE_LIT := Color("2e2838")
const EDGE_DARK := Color("0f0c13")
const UNDERSIDE := Color("100d14")
const WOOD := Color("3b2a22")
const WOOD_LIGHT := Color("6e4e36")
const WOOD_SEAM := Color("160f0d")
const LACQUER_RED := Color("8a1c2c")
const GOLD := Color("c9a45a")
# 떠 있는 발판 밑 금줄·부적
const ROPE := Color("b89a6a")
const ROPE_LIGHT := Color("dcc28e")
const PAPER := Color("f4ece0")
const INK := Color("c0303c")
const SPIRIT := Color(0.7, 0.95, 1.0)  # 혼불 빛: 창백한 하늘빛
const MIST := Color(0.45, 0.72, 1.0)

const LAYER_WORLD := 1
const LAYER_PLAYER := 4
const LEGEND := ".#=~PECXNTILJSGHYBAOKF"
const DECOR := "TILJSGHYB"
## 맵 밖으로 이어 그리는 줄 수 (위: 카메라 위쪽 한계 400px, 아래: 200px 를 덮도록)
const EXTEND_UP := 14
const EXTEND_DOWN := 8

@export var tile_size: int = 32
## 맵 텍스트 파일 (map_rows 가 비어 있을 때 사용)
@export_file("*.txt") var map_file: String = "res://levels/level_01.txt"
## 코드/테스트에서 직접 넣는 맵 (우선 적용)
@export var map_rows: PackedStringArray = PackedStringArray()
@export var enemy_scene: PackedScene
## 끄면 맵의 'E' 칸에 적을 만들지 않는다 (맵은 그대로 두고 적만 잠시 빼고 싶을 때)
@export var spawn_enemies: bool = true
## 지형 타일셋 그림 (32px 칸, 6×4 배치). 비워 두면 코드로 그린 석축·옻칠 마루를 쓴다.
## 배치: (0~2,0) 가로 한 줄 발판, (3,0) 외톨이 칸, (0~2,1~3) 3×3 덩어리, (3,1~3) 세로 한 줄 기둥,
##       (4~5,0~1) 안쪽 모서리 4개 — 대각선 칸만 빈 곳에 16px 귀퉁이를 덧그린다.
@export var terrain_tileset: Texture2D
## 뒷벽('%') 그림 — 지형 타일셋과 같은 배치. 비워 두면 뒷벽을 그리지 않는다.
@export var back_tileset: Texture2D
## 사방이 막힌 가운데 조각을 가끔 변형 조각(타일 그림의 (4~5, 2~3) 칸)으로 바꿔 넓은 바위벽이 덜 단조롭게
## (큰 돌 · 박힌 혼불 구슬 · 여우 발자국 · 반짝임). 변형 칸이 빈 타일 그림을 쓸 때는 끈다.
@export var center_variants: bool = true
## 영혼의 세계 연출: 땅 윗면에서 혼불 빛이 일렁이며 피어오르고, 작은 넋 조각이 위로 떠오른다.
@export var spirit_glow: bool = false
## 사후세계 장식: 피안화·억새·늘어진 뿌리·바람개비·등 빛·강물 (그림만, 충돌 없음)
@export var afterlife_dressing: bool = false
## 윗면 칸 가운데 피안화가 피는 비율 (0~1)
@export_range(0.0, 1.0) var flower_density: float = 0.3

## 플레이어 시작점 (발 위치, 전역 좌표)
var player_spawn: Vector2 = Vector2.ZERO
var enemies: Array[Enemy] = []
## 레벨 전체 사각형 (카메라 한계/킬 플레인 계산용)
var bounds: Rect2 = Rect2()
## 저승문(출구) 발 위치들
var exits: Array[Vector2] = []
## 이야기 속 인물이 서는 자리 ('N' 칸의 발 위치, 왼쪽부터)
var npc_spots: Array[Vector2] = []

var _rows: PackedStringArray = PackedStringArray()
## 뒤 격자 ('%' 뒷벽). 없으면 비어 있음
var _back: PackedStringArray = PackedStringArray()
var _rects: Array[Rect2] = []
## 체크포인트: {"feet": Vector2, "active": bool}
var _checkpoints: Array[Dictionary] = []
## 장식: {"kind": 글자, "feet": Vector2, "col": int, "row": int}
var _decor: Array[Dictionary] = []
## 다리: {"x0", "x1", "top", "left_end", "right_end", "seed"} — 끝 모양은 LevelProps.END_*
var _bridges: Array[Dictionary] = []
## 강물 수면: Rect2(x, 수면 y, 폭, 0)
var _water: Array[Rect2] = []
## 맨 윗줄이 통째로 벽 = 보이지 않는 천장
var _ceiling := false
var _exit_used := false


func _ready() -> void:
	add_to_group(&"level")
	build()
	GameEvents.player_respawned.connect(reset_enemies)


## 다른 맵으로 갈아 끼운다 (장이 넘어갈 때). 이전 맵의 충돌체·적·장식 노드는 즉시 트리에서 뺀다.
func load_map(path: String) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	map_rows = PackedStringArray()
	map_file = path
	player_spawn = Vector2.ZERO
	enemies.clear()
	exits.clear()
	npc_spots.clear()
	_rects.clear()
	_checkpoints.clear()
	_decor.clear()
	_bridges.clear()
	_water.clear()
	_exit_used = false
	build()


func build() -> void:
	if terrain_tileset != null:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST  # 픽셀 타일은 또렷하게
	var grids := _split_grids(map_rows if not map_rows.is_empty() else _load_rows(map_file))
	_rows = grids[0]
	_back = grids[1]
	_validate(_rows, _back)
	var cols := _rows[0].length()
	bounds = Rect2(0, 0, cols * tile_size, _rows.size() * tile_size)
	_ceiling = _rows[0].count("#") == cols
	for row in _rows.size():
		var line := _rows[row]
		var col := 0
		while col < cols:
			var ch := line[col]
			if _is_solid_char(ch):
				var start := col
				while col < cols and _is_solid_char(line[col]):
					col += 1
				_add_block(Rect2(start * tile_size, row * tile_size, (col - start) * tile_size, tile_size))
				continue
			var feet := Vector2((col + 0.5) * tile_size, (row + 1) * tile_size)
			if ch == "P":
				player_spawn = feet
			elif EnemyKinds.from_letter(ch) != &"":
				if spawn_enemies:
					_spawn_enemy(feet, EnemyKinds.from_letter(ch))
			elif ch == "C":
				_add_checkpoint(feet)
			elif ch == "X":
				_add_exit(feet)
			elif ch == "N":
				npc_spots.append(feet)
			elif DECOR.contains(ch):
				_decor.append({"kind": ch, "feet": feet, "col": col, "row": row})
			col += 1
	npc_spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)  # 맵은 위 줄부터 읽으므로 왼쪽부터로 다시 줄 세운다
	_find_bridges()
	_find_water()
	if back_tileset != null and not _back.is_empty():
		var walls := BackWalls.new()
		walls.level = self
		walls.z_index = -2
		add_child(walls)
	_add_spirit_wisps()
	if spirit_glow:
		_add_spirit_glow()
	if afterlife_dressing:
		_add_dressing()
	queue_redraw()


## 모든 적을 시작 상태로 되살린다.
func reset_enemies() -> void:
	for enemy in enemies:
		if is_instance_valid(enemy):
			enemy.reset()


## x 좌표에 가장 가까운 열에서 설 수 있는 바닥의 발 위치 (테스트·스크린샷용).
## 기본은 가장 낮은 바닥, highest 면 가장 높은 발판.
func standing_spot_near(x: float, highest: bool = false) -> Vector2:
	var cols := _rows[0].length()
	var base := clampi(int(x / tile_size), 0, cols - 1)
	var rows := range(_rows.size() - 1) if highest else range(_rows.size() - 2, -1, -1)
	for offset in cols:
		for c in [base + offset, base - offset]:
			if c < 0 or c >= cols:
				continue
			for r in rows:
				if not _is_solid_char(_rows[r][c]) and _rows[r][c] != "~" and _is_solid_char(_rows[r + 1][c]):
					return Vector2((c + 0.5) * tile_size, (r + 1) * tile_size)
	return player_spawn


## 강물 수면 높이 (수면이 없으면 INF) — 구덩이 깊이 계산용
func water_surface_y() -> float:
	var y := INF
	for span in _water:
		y = minf(y, span.position.y)
	return y


func checkpoint_count() -> int:
	return _checkpoints.size()


static func _is_solid_char(ch: String) -> bool:
	return ch == "#" or ch == "="


func _load_rows(path: String) -> PackedStringArray:
	var file := FileAccess.open(path, FileAccess.READ)
	assert(file != null, "맵 파일을 열 수 없음: %s" % path)
	var rows := PackedStringArray()
	if file == null:
		return rows
	while not file.eof_reached():
		var line := file.get_line().strip_edges(false, true)
		if not line.is_empty():
			rows.append(line)
	return rows


## '---' 줄을 기준으로 앞 격자와 뒤 격자로 나눈다.
static func _split_grids(lines: PackedStringArray) -> Array[PackedStringArray]:
	var front := PackedStringArray()
	var back := PackedStringArray()
	var in_back := false
	for line in lines:
		if line == "---":
			in_back = true
		elif in_back:
			back.append(line)
		else:
			front.append(line)
	return [front, back]


## 잘못된 맵은 조용히 깨지지 않고 즉시 원인을 알린다.
func _validate(rows: PackedStringArray, back: PackedStringArray) -> void:
	assert(not rows.is_empty(), "맵이 비어 있습니다.")
	var width := rows[0].length()
	var spawns := 0
	for r in rows.size():
		assert(rows[r].length() == width, "맵 %d행 길이 %d ≠ %d" % [r, rows[r].length(), width])
		for c in rows[r].length():
			var ch := rows[r][c]
			assert(LEGEND.contains(ch), "맵 (%d,%d) 알 수 없는 문자 '%s'" % [r, c, ch])
			if ch == "P":
				spawns += 1
	assert(spawns == 1, "플레이어 시작점 'P' 는 정확히 1개여야 합니다 (현재 %d개)." % spawns)
	if not back.is_empty():
		assert(back.size() == rows.size(), "뒤 격자 줄 수 %d ≠ %d" % [back.size(), rows.size()])
		for r in back.size():
			assert(back[r].length() == width, "뒤 격자 %d행 길이 %d ≠ %d" % [r, back[r].length(), width])


func _add_block(rect: Rect2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = LAYER_WORLD
	body.collision_mask = 0
	body.position = rect.get_center()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = rect.size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	_rects.append(rect)


func _spawn_enemy(feet: Vector2, kind: StringName = &"lantern") -> void:
	if enemy_scene == null:
		push_warning("enemy_scene 이 지정되지 않아 적 글자를 무시합니다.")
		return
	var enemy := enemy_scene.instantiate() as Enemy
	enemy.kind = kind
	enemy.position = feet - Vector2(0, EnemyKinds.half_size(kind).y)
	add_child(enemy)
	enemies.append(enemy)


func _add_checkpoint(feet: Vector2) -> void:
	var index := _checkpoints.size()
	_checkpoints.append({"feet": feet, "active": false})
	var area := _trigger_area(feet - Vector2(0, tile_size), Vector2(tile_size, tile_size * 2))
	area.body_entered.connect(_on_checkpoint_entered.bind(index))


## 저승문: 문 안쪽(두 기둥 사이)에 들어서면 다음 장으로
func _add_exit(feet: Vector2) -> void:
	exits.append(feet)
	var area := _trigger_area(feet - Vector2(0, tile_size * 1.5 + 10.0), Vector2(tile_size * 2, tile_size * 3))
	area.body_entered.connect(_on_exit_entered)


func _trigger_area(center: Vector2, size: Vector2) -> Area2D:
	var area := Area2D.new()
	area.collision_layer = 0
	area.collision_mask = LAYER_PLAYER
	area.monitorable = false
	area.position = center
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = size
	shape.shape = box
	area.add_child(shape)
	add_child(area)
	return area


func _on_checkpoint_entered(body: Node2D, index: int) -> void:
	var player := body as Player
	if player == null or player.is_dead() or _checkpoints[index]["active"]:
		return
	for checkpoint in _checkpoints:
		checkpoint["active"] = false
	_checkpoints[index]["active"] = true
	player.set_checkpoint_feet(_checkpoints[index]["feet"])
	GameEvents.checkpoint_reached.emit(player.spawn_position)
	queue_redraw()


func _on_exit_entered(body: Node2D) -> void:
	var player := body as Player
	if player == null or player.is_dead() or _exit_used:
		return
	_exit_used = true
	GameEvents.level_exit_reached.emit()


## 가로로 이어진 '=' 를 다리 한 줄로 묶는다. 끝 모양: 바위에 닿으면 걸침, 틈 건너편(8칸 안)에
## 같은 줄 다리가 또 있으면 부서진 끝, 아니면 그냥 끝남(나루터).
func _find_bridges() -> void:
	var ts := float(tile_size)
	for r in _rows.size():
		var c := 0
		var cols := _rows[r].length()
		while c < cols:
			if _rows[r][c] != "=":
				c += 1
				continue
			var start := c
			while c < cols and _rows[r][c] == "=":
				c += 1
			_bridges.append({"x0": start * ts, "x1": c * ts, "top": r * ts,
				"left_end": _bridge_end(r, start - 1, -1), "right_end": _bridge_end(r, c, 1), "seed": start * 31 + r})


func _bridge_end(r: int, c: int, dir: int) -> int:
	if _cell(c, r) == "#":
		return LevelProps.END_ANCHOR
	for k in 8:
		var cc := c + dir * k
		if cc >= 0 and cc < _rows[r].length() and _rows[r][cc] == "=":
			return LevelProps.END_BROKEN
	return LevelProps.END_FREE


## '~' 칸 가운데 위가 물이 아닌 칸 = 수면. 가로로 이어진 수면을 한 줄로 묶는다.
func _find_water() -> void:
	var ts := float(tile_size)
	for r in _rows.size():
		var c := 0
		var cols := _rows[r].length()
		while c < cols:
			if _rows[r][c] != "~" or _cell(c, r - 1) == "~":
				c += 1
				continue
			var start := c
			while c < cols and _rows[r][c] == "~" and _cell(c, r - 1) != "~":
				c += 1
			_water.append(Rect2(start * ts, r * ts + ts * 0.25, (c - start) * ts, 0.0))


# ───────────────────────────── 그림 ─────────────────────────────

## 그림용 칸 읽기: 좌우 맵 밖은 벽, 천장 줄은 그 아래 줄처럼(하늘), 맵 아래는 마지막 줄이 이어지는 것처럼.
func _cell(c: int, r: int) -> String:
	if c < 0 or c >= _rows[0].length():
		return "#"
	if r < 0 and not _ceiling:
		return "#"
	var rr := clampi(r, 1 if _ceiling and _rows.size() > 1 else 0, _rows.size() - 1)
	return _rows[rr][c]


func _back_cell(c: int, r: int) -> bool:
	if _back.is_empty():
		return false
	if c < 0 or c >= _back[0].length():
		return false
	var rr := clampi(r, 0, _back.size() - 1)
	return _back[rr][c] == "%"


## 지형 타일 이음새 판단용: 바위 칸만 (다리는 지형과 따로 그린다)
func _solid(c: int, r: int) -> bool:
	return _cell(c, r) == "#"


## 칸마다 고정된 0~1 값 (무늬가 매번 같게)
func _hash(c: int, r: int) -> float:
	var h := (c * 73856093) ^ (r * 19349663)
	return float(posmod(h, 1000)) / 1000.0


func _draw_rows() -> Array:
	var first := -EXTEND_UP if _ceiling else 0
	return range(first, _rows.size() + EXTEND_DOWN)


func _draw() -> void:
	if _rows.is_empty():
		return
	var ts := float(tile_size)
	_draw_pit_mist()
	for decor in _decor:
		match decor["kind"]:
			"T":
				LevelProps.torii(self, decor["feet"], decor["col"])
			"I":
				LevelProps.tunnel_torii(self, decor["feet"], decor["col"])
			"B":
				LevelProps.ferry_boat(self, decor["feet"], _boat_rope_x(decor["col"], decor["row"]))
	for feet in exits:
		LevelProps.exit_gate(self, feet)
	var cols := _rows[0].length()
	for r in _draw_rows():
		for c in cols:
			if _cell(c, r) == "#":
				if terrain_tileset != null:
					_draw_tileset_tile(c, r, ts)
				else:
					_draw_tile(c, r, ts)
	for bridge in _bridges:
		LevelProps.bridge_run(self, bridge["x0"], bridge["x1"], bridge["top"],
			bridge["left_end"], bridge["right_end"], bridge["seed"])
	for decor in _decor:
		var feet: Vector2 = decor["feet"]
		match decor["kind"]:
			"L":
				LevelProps.stone_lantern(self, feet)
			"J":
				LevelProps.jizo(self, feet)
			"S":
				LevelProps.stone_stacks(self, feet, decor["col"] * 7 + decor["row"])
			"G":
				LevelProps.graves(self, feet, decor["col"] * 5 + decor["row"])
			"H":
				LevelProps.hokora(self, feet)
	for checkpoint in _checkpoints:
		LevelProps.checkpoint(self, checkpoint["feet"], checkpoint["active"])


## 나룻배 밧줄을 맬 기둥: 같은 줄 왼쪽 가장 가까운 바위 칸의 오른쪽 면 (배 발 위치 기준 x, 없으면 0)
func _boat_rope_x(col: int, row: int) -> float:
	for k in range(1, 7):
		if _cell(col - k, row) == "#":
			return -(k - 0.5) * tile_size
	return 0.0


## 다리 초롱 위치 (LevelLights 가 읽는다)
func bridge_lamps() -> PackedVector2Array:
	var out := PackedVector2Array()
	for bridge in _bridges:
		out.append_array(LevelProps.bridge_lamps(bridge["x0"], bridge["x1"], bridge["top"],
			bridge["left_end"], bridge["right_end"], bridge["seed"]))
	return out


func _draw_tile(c: int, r: int, ts: float) -> void:
	var p := Vector2(c * ts, r * ts)
	var half := ts * 0.5
	# 석축: 한 칸에 벽돌 두 줄, 줄마다 이음매를 엇갈리게
	draw_rect(Rect2(p, Vector2(ts, ts)), STONE)
	for k in 2:
		var y := p.y + k * half
		var joint := half if (c + r + k) % 2 == 0 else 0.0
		draw_rect(Rect2(p.x + 1, y + 1, ts - 2, 1), STONE_LIGHT)
		draw_rect(Rect2(p.x, y + half - 1, ts, 1), MORTAR)
		draw_rect(Rect2(p.x + joint, y, 1, half), MORTAR)
	if _hash(c, r) < 0.18:
		draw_rect(Rect2(p.x + 6 + _hash(r, c) * 16, p.y + 6, 3, 2), EDGE_LIT)
	var top := not _solid(c, r - 1)
	var bottom := not _solid(c, r + 1)
	if not _solid(c - 1, r):
		draw_rect(Rect2(p.x, p.y, 1, ts), EDGE_LIT)
	if not _solid(c + 1, r):
		draw_rect(Rect2(p.x + ts - 1, p.y, 1, ts), EDGE_DARK)
	if top:
		# 옻칠 나무 마루: 밝은 윗면, 판자 이음, 붉은 테, 두 칸마다 금 징
		draw_rect(Rect2(p.x, p.y, ts, 9), WOOD)
		draw_rect(Rect2(p.x, p.y, ts, 2), WOOD_LIGHT)
		draw_rect(Rect2(p.x + (half if c % 2 == 0 else 0.0), p.y + 2, 1, 7), WOOD_SEAM)
		draw_rect(Rect2(p.x, p.y + 9, ts, 1), WOOD_SEAM)
		draw_rect(Rect2(p.x, p.y + 10, ts, 2), LACQUER_RED)
		if c % 2 == 0:
			draw_rect(Rect2(p.x + half - 1, p.y + 4, 2, 2), GOLD)
	if bottom and r > 0 and r < _rows.size() - 1:
		draw_rect(Rect2(p.x, p.y + ts - 4, ts, 4), UNDERSIDE)
		if top:
			_draw_hangings(c, r, p, ts)


## 타일셋 그림으로 한 칸: 상하좌우가 비었는지로 조각을 고르고, 안쪽 모서리는 귀퉁이만 덧그린다.
func _draw_tileset_tile(c: int, r: int, ts: float) -> void:
	var p := Vector2(c * ts, r * ts)
	_draw_autotile(self, terrain_tileset, p, ts, _solid, c, r)
	if not _solid(c, r - 1) and not _solid(c, r + 1) and r > 0 and r < _rows.size() - 1:
		_draw_hangings(c, r, p, ts)  # 떠 있는 발판 밑 금줄·부적은 신사 느낌을 위해 그대로


## 6×4 배치 타일셋 공용 자동 이음: filled(c, r) 로 이웃이 차 있는지 판단한다. ci 에 그린다.
func _draw_autotile(ci: CanvasItem, tex: Texture2D, p: Vector2, ts: float, filled: Callable, c: int, r: int, tint: Color = Color.WHITE) -> void:
	var n: bool = not filled.call(c, r - 1)
	var s: bool = not filled.call(c, r + 1)
	var w: bool = not filled.call(c - 1, r)
	var e: bool = not filled.call(c + 1, r)
	var piece: Vector2i
	if n and s:
		piece = Vector2i(3, 0) if w and e else Vector2i(0 if w else (2 if e else 1), 0)
	elif w and e:
		piece = Vector2i(3, 1 if n else (3 if s else 2))
	else:
		piece = Vector2i(0 if w else (2 if e else 1), 1 if n else (3 if s else 2))
	# 안쪽 모서리: 두 이웃은 막혔는데 그 사이 대각선만 비었을 때 (그림 속 (4,0) 남동 … (5,1) 북서)
	var corners: Array = []
	for corner in [
			[Vector2i(1, 1), Vector2i(4, 0)], [Vector2i(-1, 1), Vector2i(5, 0)],
			[Vector2i(1, -1), Vector2i(4, 1)], [Vector2i(-1, -1), Vector2i(5, 1)]]:
		var d: Vector2i = corner[0]
		if filled.call(c + d.x, r) and filled.call(c, r + d.y) and not filled.call(c + d.x, r + d.y):
			corners.append(corner)
	# 변형 그림은 가운데에 있어 귀퉁이를 덧그리면 잘리므로, 안쪽 모서리가 없는 칸에만
	if piece == Vector2i(1, 2) and center_variants and corners.is_empty():
		piece = _center_variant(c, r)
	var src := float(tex.get_width()) / 6.0  # 그림 속 칸 크기
	ci.draw_texture_rect_region(tex, Rect2(p, Vector2(ts, ts)), Rect2(Vector2(piece) * src, Vector2(src, src)), tint)
	for corner in corners:
		var d: Vector2i = corner[0]
		var q := Vector2(0.5 if d.x > 0 else 0.0, 0.5 if d.y > 0 else 0.0)  # 그 대각선 쪽 귀퉁이
		var from := (Vector2(corner[1]) + q) * src
		ci.draw_texture_rect_region(tex, Rect2(p + q * ts, Vector2(ts, ts) * 0.5), Rect2(from, Vector2(src, src) * 0.5), tint)


## 가운데 조각 고르기: 대부분 기본, 16% 는 변형 (큰 돌 10% · 혼불 구슬 2.5% · 여우 발자국 2% · 반짝임 1.5%)
func _center_variant(c: int, r: int) -> Vector2i:
	var h := _hash(c * 3 + 11, r * 7 + 5)
	if h < 0.84:
		return Vector2i(1, 2)
	if h < 0.94:
		return Vector2i(4, 2)
	if h < 0.965:
		return Vector2i(5, 2)
	if h < 0.985:
		return Vector2i(4, 3)
	return Vector2i(5, 3)


## 뒷벽: 바위 지형에 붙은 쪽은 이음새 없이 이어지게 (지형도 '차 있음'으로 본다).
## 강물 뒤 층보다도 뒤에 있어야 하므로 따로 BackWalls 노드(z -2)가 이 함수를 불러 그린다.
func draw_back_walls(ci: CanvasItem) -> void:
	var ts := float(tile_size)
	var filled := func(c: int, r: int) -> bool: return _back_cell(c, r) or _solid(c, r)
	for r in _draw_rows():
		for c in _rows[0].length():
			if _back_cell(c, r) and not _solid(c, r):
				_draw_autotile(ci, back_tileset, Vector2(c * ts, r * ts), ts, filled, c, r)


## 떠 있는 발판 밑: 금줄(새끼줄) + 지그재그 종이 + 가끔 부적
func _draw_hangings(c: int, r: int, p: Vector2, ts: float) -> void:
	var y := p.y + ts + 2
	draw_rect(Rect2(p.x, y, ts, 3), ROPE)
	draw_rect(Rect2(p.x, y, ts, 1), ROPE_LIGHT)
	for x in range(0, int(ts), 6):
		draw_rect(Rect2(p.x + x, y + 1, 2, 2), ROPE.darkened(0.3))
	if c % 2 == 0:
		var sx := p.x + ts * 0.5
		draw_polyline(PackedVector2Array([
			Vector2(sx, y + 3), Vector2(sx + 3, y + 6), Vector2(sx - 1, y + 9), Vector2(sx + 3, y + 12), Vector2(sx, y + 15)]), PAPER, 2.0)
	if _hash(c, r) > 0.55:
		var tx := p.x + 4 + _hash(r, c) * (ts - 12)
		draw_rect(Rect2(tx, y + 3, 5, 13), PAPER)
		draw_rect(Rect2(tx + 2, y + 6, 1, 7), INK)


## 물이 없는 구덩이 바닥의 혼령 안개
func _draw_pit_mist() -> void:
	var ts := float(tile_size)
	var last := _rows.size() - 1
	for c in _rows[0].length():
		if _rows[last][c] != ".":
			continue
		for band in 8:
			var a := 0.03 + band * 0.035
			draw_rect(Rect2(c * ts, bounds.end.y - (8 - band) * ts * 0.5, ts, ts * 0.5), Color(MIST, a))


# ───────────────────────────── 움직이는 층 ─────────────────────────────

## 바닥 위를 떠다니는 혼령 불꽃 (위치는 맵에서 고정, 움직임만 시간에 따라)
func _add_spirit_wisps() -> void:
	if map_rows.size() > 0:
		return  # 테스트용 작은 맵에는 붙이지 않는다
	var spots := PackedVector2Array()
	var ts := float(tile_size)
	for c in range(2, _rows[0].length() - 2):
		if _hash(c, 7) > 0.16:
			continue
		for r in range(1, _rows.size() - 1):
			if not _is_solid_char(_rows[r][c]) and _is_solid_char(_rows[r + 1][c]):
				spots.append(Vector2((c + 0.5) * ts, (r + 1) * ts - ts * (1.2 + _hash(c, 3) * 1.6)))
				break
	var wisps := SpiritWisps.new()
	wisps.spots = spots
	wisps.color = SPIRIT
	wisps.z_index = 5
	add_child(wisps)


## 땅 윗면·발판 밑면을 따라 혼불 빛 띠를 두르고, 윗면 곳곳에서 넋 조각이 피어오르게 한다.
func _add_spirit_glow() -> void:
	var glow := SpiritGlow.new()
	glow.color = SPIRIT
	var ts := float(tile_size)
	var last := _rows.size() - 1
	for r in _rows.size():
		if _ceiling and r == 0:
			continue
		for edge in [-1, 1]:  # -1: 윗면, 1: 밑면
			if edge == 1 and r >= last:
				continue
			var c := 0
			while c < _rows[r].length():
				if not (_solid(c, r) and not _solid(c, r + edge)):
					c += 1
					continue
				var start := c
				while c < _rows[r].length() and _solid(c, r) and not _solid(c, r + edge):
					c += 1
				var y := r * ts if edge == -1 else (r + 1) * ts
				var rect := Rect2(start * ts, y, (c - start) * ts, 0.0)
				if edge == -1:
					glow.tops.append(rect)
					for k in range(start, c):
						if _hash(k, r) < 0.45:
							glow.motes.append(Vector3((k + _hash(r, k)) * ts, y, _hash(k * 7, r * 3)))
				else:
					glow.undersides.append(rect)
	add_child(glow)


## 사후세계 장식 층: 꽃·풀·뿌리(LevelFlora), 등 빛(LevelLights), 강물(SpiritRiver 뒤/앞)
func _add_dressing() -> void:
	var ts := float(tile_size)
	var flora := LevelFlora.new()
	var occupied := {}
	for decor in _decor:
		occupied[Vector2i(decor["col"], decor["row"])] = true
	for checkpoint in _checkpoints:
		var feet: Vector2 = checkpoint["feet"]
		occupied[Vector2i(int(feet.x / ts), int(feet.y / ts) - 1)] = true
	for feet in exits:
		for dc in range(-3, 4):
			occupied[Vector2i(int(feet.x / ts) + dc, int(feet.y / ts) - 1)] = true
	for feet in npc_spots:
		for dc in range(-1, 2):
			occupied[Vector2i(int(feet.x / ts) + dc, int(feet.y / ts) - 1)] = true
	var spawn_cell := Vector2i(int(player_spawn.x / ts), int(player_spawn.y / ts) - 1)
	occupied[spawn_cell] = true
	var last := _rows.size() - 1
	for r in range(1, _rows.size()):
		for c in _rows[r].length():
			if _rows[r][c] != "#":
				continue
			var above := _rows[r - 1][c]
			var top := Vector2((c + 0.5) * ts, r * ts)
			if above == "." and not occupied.has(Vector2i(c, r - 1)):
				var roll := _hash(c * 3, r)
				if roll < flower_density:
					flora.flowers.append(Vector3(top.x, top.y, c * 13 + r))
				elif roll < flower_density + 0.22:
					flora.grass.append(Vector3(top.x, top.y, c * 17 + r))
			if r < last and _rows[r + 1][c] == "." and _hash(c, r * 5) < 0.5:
				flora.roots.append(Vector3(top.x, (r + 1) * ts, c * 11 + r))
	var ghosts := LevelFlora.new()  # 떠도는 넋은 지형·소품 뒤에 (바위 속으로 겹쳐 보이지 않게)
	ghosts.z_index = -1
	ghosts.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # 떠도는 넋 그림은 부드럽게
	for decor in _decor:
		if decor["kind"] == "Y":
			ghosts.souls.append(Vector3(decor["feet"].x, decor["feet"].y, decor["col"] * 13 + decor["row"]))
		if decor["kind"] == "J":
			flora.pinwheels.append(decor["feet"] + Vector2(-12.0 if int(decor["col"]) % 2 == 0 else 12.0, 0.0))
	# 강가 갈대: 수면 양끝 기슭의 윗면
	for span in _water:
		for side in [-1, 1]:
			var col := int(span.position.x / ts) - 1 if side == -1 else int(span.end.x / ts)
			for r in range(int(span.position.y / ts), 0, -1):
				if _cell(col, r) == "#" and not _is_solid_char(_cell(col, r - 1)):
					var edge_x := (col + 1) * ts if side == -1 else col * ts
					flora.reeds.append(Vector3(edge_x - side * 6.0, r * ts, col * 7 + r))
					break
	add_child(flora)
	if not ghosts.souls.is_empty():
		add_child(ghosts)
	var lights := LevelLights.new()
	lights.level = self
	add_child(lights)
	if not _water.is_empty():
		var bottom := bounds.end.y + EXTEND_DOWN * ts
		for front in [false, true]:
			var river := SpiritRiver.new()
			river.spans = _water
			river.bottom = bottom
			river.front = front
			river.z_index = 6 if front else -1
			add_child(river)


## 장식 위치 읽기 (LevelLights 용)
func decor_positions(kind: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	for decor in _decor:
		if decor["kind"] == kind:
			out.append(decor["feet"])
	return out


func checkpoint_states() -> Array[Dictionary]:
	return _checkpoints


## 뒷벽 층: 지형·강물보다 뒤
class BackWalls:
	extends Node2D
	var level: AsciiLevel

	func _draw() -> void:
		level.draw_back_walls(self)


class SpiritWisps:
	extends Node2D
	var spots := PackedVector2Array()
	var color := Color.WHITE
	var _t := 0.0

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	## 원은 삼각형이 많아 비싸다 → 부드러운 빛 그림 한 장 + 심지 사각형. 같은 종류끼리 모아 그려 묶이게 한다.
	func _draw() -> void:
		var view := LevelProps.view_rect(self, 40.0)
		var points := PackedVector2Array()
		var flickers := PackedFloat32Array()
		for i in spots.size():
			var phase := float(i) * 1.7
			var p := spots[i] + Vector2(sin(_t * 0.7 + phase) * 6.0, sin(_t * 1.3 + phase) * 4.0)
			if not view.has_point(p):
				continue
			points.append(p)
			flickers.append(0.75 + 0.25 * sin(_t * 5.0 + phase))
		for k in points.size():
			LevelProps.soft_blob(self, points[k], Vector2(12, 12), Color(color, 0.42 * flickers[k]))
		for k in points.size():
			var p := points[k]
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(color, 0.85 * flickers[k]))
			draw_rect(Rect2(p + Vector2(-1, -7 - 2 * sin(_t * 3.0 + k)), Vector2(2, 2)), Color(color, 0.5 * flickers[k]))


class SpiritGlow:
	extends Node2D
	var tops: Array[Rect2] = []
	var undersides: Array[Rect2] = []
	var motes := PackedVector3Array()  # x, 바닥 y, 위상(0~1)
	var color := Color.WHITE
	var _t := 0.0

	func _ready() -> void:
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = add
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var view := LevelProps.view_rect(self, 80.0)
		# 윗면: 위로 갈수록 옅어지는 빛. 밝기가 물결처럼 옆으로 흘러간다 (마디 경계의 밝기를 이어 붙여 매끄럽게)
		for top in tops:
			if top.end.x < view.position.x or top.position.x > view.end.x or top.position.y < view.position.y or top.position.y - 30.0 > view.end.y:
				continue
			var x := maxf(top.position.x, view.position.x - fposmod(view.position.x - top.position.x, 16.0))
			var x_end := minf(top.end.x, view.end.x)
			while x < x_end:
				var x2 := minf(x + 16.0, top.end.x)
				var y := top.position.y
				var a1 := _pulse(x)
				var a2 := _pulse(x2)
				_gradient(x, x2, y, y - 26.0, a1 * 0.16, a2 * 0.16)
				_gradient(x, x2, y, y - 6.0, a1 * 0.18, a2 * 0.18)
				x = x2
		# 밑면: 아래로 은은하게 새는 빛
		for under in undersides:
			if not view.intersects(Rect2(under.position, Vector2(under.size.x, 12.0))):
				continue
			var y := under.position.y
			_gradient(under.position.x, under.end.x, y, y + 12.0, 0.07, 0.07)
		_draw_motes(view)

	func _pulse(x: float) -> float:
		return 0.55 + 0.45 * sin(_t * 1.6 - x * 0.03)

	## x1~x2 구간, y_from 에서 알파 a1/a2 로 시작해 y_to 에서 0 이 되는 띠
	func _gradient(x1: float, x2: float, y_from: float, y_to: float, a1: float, a2: float) -> void:
		draw_polygon(PackedVector2Array([Vector2(x1, y_from), Vector2(x2, y_from), Vector2(x2, y_to), Vector2(x1, y_to)]),
			PackedColorArray([Color(color, a1), Color(color, a2), Color(color, 0.0), Color(color, 0.0)]))

	## 넋 조각: 바닥에서 피어올라 흔들리며 사라진다 (빛 번짐을 먼저 모두, 그다음 점을 모두)
	func _draw_motes(view: Rect2) -> void:
		var points := PackedVector2Array()
		var alphas := PackedFloat32Array()
		for m in motes:
			if m.x < view.position.x or m.x > view.end.x or m.y < view.position.y or m.y - 90.0 > view.end.y:
				continue
			var life := fposmod(_t * 0.3 + m.z, 1.0)
			points.append(Vector2(m.x + sin(_t * 1.7 + m.z * 6.0) * 4.0, m.y - 4.0 - life * 80.0).round())
			alphas.append(sin(life * PI))
		for k in points.size():
			LevelProps.soft_blob(self, points[k] + Vector2.ONE, Vector2(7, 7), Color(color, 0.2 * alphas[k]))
		for k in points.size():
			draw_rect(Rect2(points[k], Vector2(2, 2)), Color(color, 0.85 * alphas[k]))
