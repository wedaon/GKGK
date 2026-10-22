class_name SoulTrail
extends Node2D
## 풀린 넋 행렬: 인도총에 미련의 매듭이 풀린 넋은 작은 넋 불빛(SoulArt 의 넋 불빛 그림 4색)이 되어
## 여우비 뒤를 졸졸 따라온다. 석등(체크포인트)에 불이 켜지면 석등을 한 바퀴 돌고 하늘로 올라가고(GameEvents.souls_guided),
## 장 끝 문에 들어서도 함께 올라간다. 여우비가 쓰러지거나 R 로 다시 시작하면 놀라서 흩어진다 (적도 되살아나므로).
## 대화 중(게임이 멈췄을 때)에도 움직이도록 항상 처리한다.

## 행렬 간격: 앞 넋이 지나간 길을 이 시간(초)만큼 늦게 따라간다
const GAP_TIME := 0.16
const HISTORY_STEP := 1.0 / 60.0
const HISTORY_MAX := 600
const JOIN_TIME := 0.7
const ASCEND_TIME := 2.4
const SCATTER_TIME := 0.9

enum State { JOIN, FOLLOW, ASCEND, SCATTER }

@export var player_path: NodePath

var _player: Player
## {"pos", "state", "t", "seed", "variant", "from", "lamp", "keep", "tail"}
var _souls: Array[Dictionary] = []
## 여우비가 지나간 자리 (최근 것이 앞)
var _history := PackedVector2Array()
var _history_timer := 0.0
var _clock := 0.0
var _seed := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 9  # 여우비(10) 바로 뒤
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_player = get_node_or_null(player_path) as Player
	GameEvents.enemy_killed.connect(func(_enemy: Node2D, pos: Vector2) -> void: add_soul(pos))
	GameEvents.checkpoint_reached.connect(_on_checkpoint_reached)
	GameEvents.player_respawned.connect(scatter)


## 따라오는 넋 수
func following_count() -> int:
	var n := 0
	for soul in _souls:
		if soul["state"] == State.FOLLOW or soul["state"] == State.JOIN:
			n += 1
	return n


## 넋 하나가 pos 에서 풀려나 행렬 끝에 붙는다. keep 이면 여우비가 쓰러져도 흩어지지 않는다 (이야기 속 넋)
func add_soul(pos: Vector2, keep: bool = false) -> void:
	_seed += 1
	_souls.append({"pos": pos, "from": pos, "state": State.JOIN, "t": 0.0, "seed": _seed * 1.37,
		"variant": _seed % SoulArt.LIGHTS.size(), "lamp": Vector2.ZERO, "keep": keep})


## 따라오던 넋이 모두 lamp(석등 빛) 쪽으로 가서 하늘로 올라간다. 올라간 수를 돌려준다.
func guide_all(lamp: Vector2) -> int:
	var count := 0
	for soul in _souls:
		if soul["state"] == State.FOLLOW or soul["state"] == State.JOIN:
			soul["state"] = State.ASCEND
			soul["from"] = soul["pos"]
			soul["lamp"] = lamp
			soul["t"] = -count * 0.12  # 차례로 출발
			count += 1
	if count > 0:
		GameEvents.souls_guided.emit(count, lamp)
	return count


## 넋 하나를 그 자리에서 바로 하늘로 올려 보낸다 (이야기 속 넋이 미련을 푼 순간)
func release(pos: Vector2) -> void:
	add_soul(pos)
	var soul: Dictionary = _souls.back()
	soul["state"] = State.ASCEND
	soul["lamp"] = pos + Vector2(0, -24)


## 놀라서 흩어진다 (따라오던 넋만. 이야기 속 넋은 여우비 곁으로 다시 모인다)
func scatter() -> void:
	_history.clear()
	for soul in _souls:
		if soul["state"] != State.FOLLOW and soul["state"] != State.JOIN:
			continue
		if soul.get("keep", false):
			if is_instance_valid(_player):
				soul["pos"] = _player.global_position + Vector2(0, -20)
			continue
		soul["state"] = State.SCATTER
		soul["from"] = soul["pos"]
		soul["t"] = 0.0


func clear() -> void:
	_souls.clear()
	_history.clear()


func _on_checkpoint_reached(_spawn: Vector2) -> void:
	var level := get_tree().get_first_node_in_group(&"level") as AsciiLevel
	if level == null:
		return
	for checkpoint in level.checkpoint_states():
		if checkpoint["active"]:
			guide_all(LevelProps.checkpoint_light(checkpoint["feet"]))
			return


func _process(delta: float) -> void:
	_clock += delta
	if is_instance_valid(_player) and not get_tree().paused:
		_history_timer -= delta
		if _history_timer <= 0.0:
			_history_timer = HISTORY_STEP
			_history.insert(0, _player.global_position + Vector2(0, -16))
			if _history.size() > HISTORY_MAX:
				_history.resize(HISTORY_MAX)
	var rank := 0  # 먼저 풀린 넋이 여우비 바로 뒤
	var done: Array[int] = []
	for i in _souls.size():
		var soul: Dictionary = _souls[i]
		var before: Vector2 = soul["pos"]
		soul["t"] += delta
		match soul["state"]:
			State.JOIN, State.FOLLOW:
				_follow(soul, rank, delta)
				rank += 1
			State.ASCEND:
				soul["pos"] = _ascend_position(soul)
				if soul["t"] >= ASCEND_TIME:
					done.append(i)
			State.SCATTER:
				var dir := Vector2.from_angle(float(soul["seed"]) * 2.3)
				var k: float = soul["t"] / SCATTER_TIME
				soul["pos"] = (soul["from"] as Vector2) + dir * 60.0 * k + Vector2(0, -30.0 * k)
				if soul["t"] >= SCATTER_TIME:
					done.append(i)
		# 꼬리는 움직이는 반대쪽으로 (멈춰 있으면 아래로 늘어진다)
		var moved: Vector2 = (soul["pos"] as Vector2) - before
		var want := (Vector2.DOWN * 0.6 - moved.normalized() * minf(moved.length() * 0.8, 1.0)).normalized()
		soul["tail"] = (soul.get("tail", Vector2.DOWN) as Vector2).lerp(want, 1.0 - exp(-delta * 8.0)).normalized()
	for k in range(done.size() - 1, -1, -1):
		_souls.remove_at(done[k])
	queue_redraw()


## 행렬에서 rank 번째 자리: 여우비가 지나간 길을 조금 늦게 밟아 간다
func _follow(soul: Dictionary, rank: int, delta: float) -> void:
	var target := Vector2.ZERO
	if not _history.is_empty():
		var index := mini(int((rank + 1) * GAP_TIME / HISTORY_STEP), _history.size() - 1)
		target = _history[index]
	elif is_instance_valid(_player):
		target = _player.global_position
	var seed: float = soul["seed"]
	target += Vector2(sin(_clock * 1.7 + seed) * 4.0, sin(_clock * 2.6 + seed * 2.0) * 3.0 - 6.0)
	if soul["state"] == State.JOIN:
		# 풀려난 자리에서 통 하고 떠올랐다가 행렬로 날아온다
		var k: float = clampf(soul["t"] / JOIN_TIME, 0.0, 1.0)
		var hop := (soul["from"] as Vector2) + Vector2(0, -26.0 * sin(minf(k * 2.0, 1.0) * PI * 0.5))
		soul["pos"] = hop.lerp(target, smoothstep(0.35, 1.0, k))
		if k >= 1.0:
			soul["state"] = State.FOLLOW
		return
	var pos: Vector2 = soul["pos"]
	soul["pos"] = pos.lerp(target, 1.0 - exp(-delta * 9.0))


## 석등으로 날아가 한 바퀴 돌고 하늘로 올라간다
func _ascend_position(soul: Dictionary) -> Vector2:
	var t: float = maxf(soul["t"], 0.0)
	var lamp: Vector2 = soul["lamp"]
	var seed: float = soul["seed"]
	if t < 0.6:
		return (soul["from"] as Vector2).lerp(lamp + Vector2(0, -6), smoothstep(0.0, 1.0, t / 0.6))
	var k := (t - 0.6) / (ASCEND_TIME - 0.6)
	var angle := seed + k * TAU * 1.2
	var radius := 18.0 * (1.0 - k)
	return lamp + Vector2(cos(angle) * radius, -6.0 + sin(angle) * radius * 0.5 - 260.0 * k * k)


func _draw() -> void:
	var view := LevelProps.view_rect(self, 60.0)
	for soul in _souls:
		var pos: Vector2 = soul["pos"]
		if not view.has_point(pos):
			continue
		var alpha := 1.0
		match soul["state"]:
			State.ASCEND:
				alpha = 1.0 - smoothstep(0.55, 1.0, float(soul["t"]) / ASCEND_TIME)
			State.SCATTER:
				alpha = 1.0 - float(soul["t"]) / SCATTER_TIME
		var tail: Vector2 = soul.get("tail", Vector2.DOWN)
		draw_soul(self, pos, int(soul["variant"]), _clock + float(soul["seed"]), alpha, clampf(tail.x * 0.7, -0.6, 0.6))


## 넋 불빛 하나: 부드러운 빛 번짐 + 넋 불빛 그림 (variant = 색 번호). tilt 만큼 불꽃 꼬리가 기운다 (움직이는 반대쪽).
## 다른 곳(이야기 무대)에서도 같은 모습으로 쓴다. size 1 = 게임 속 크기.
static func draw_soul(ci: CanvasItem, pos: Vector2, variant: int, t: float, alpha: float = 1.0, tilt: float = 0.0, size: float = 1.0) -> void:
	var k := posmod(variant, SoulArt.LIGHTS.size())
	LevelProps.soft_blob(ci, pos, Vector2(16, 16) * size, Color(SoulArt.LIGHT_GLOW[k], 0.32 * alpha))
	var bob := sin(t * 3.0) * 0.6 * size
	SoulArt.draw(ci, SoulArt.LIGHTS[k], pos + Vector2(0, bob), size, false, Color(1, 1, 1, alpha), tilt + sin(t * 2.3) * 0.06)
