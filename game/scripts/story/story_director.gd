class_name StoryDirector
extends Node
## 게임 속 이야기 감독: 장마다 StoryScript 의 이야기 지점을 지켜보다가 때가 되면 대화창(StoryDialog)을 띄운다.
## 장 시작 · 구간 진입 · 석등에 불 · 넋 인물에게 다가감 · 장 끝 문. 한 번 본 지점은 SaveGame 에 적어 다시 띄우지 않는다.
## 넋 인물(StoryNpc)은 맵의 'N' 칸에 LevelCatalog 의 "npcs" 순서대로 세운다. 미련을 푼 넋은 다음에 오면 없다.

## 넋 인물에게 이만큼 다가가면 대화 (발 사이 거리, px)
const TALK_DISTANCE := 76.0
## 이만큼 가까워지면 머리 위에 "…" 말풍선
const BECKON_DISTANCE := 300.0
## 떠도는 넋의 혼잣말이 들리는 거리
const WHISPER_DISTANCE := 340.0
## 장 시작 대사는 제목 카드가 다 뜬 뒤에
const START_DELAY := 1.5

var main: Node
var dialog: StoryDialog
var trail: SoulTrail
var chapter := 0

var _beats: Array = []
var _npcs: Dictionary = {}
## 지금 대화 중인 이야기 지점 (연출이 어느 인물을 움직일지 알려고)
var _current: Dictionary = {}
var _first_kill_done := false


func setup(main_node: Node, story_dialog: StoryDialog, soul_trail: SoulTrail) -> void:
	main = main_node
	dialog = story_dialog
	trail = soul_trail
	dialog.line_started.connect(_on_line_started)
	GameEvents.checkpoint_reached.connect(_on_checkpoint_reached)
	GameEvents.enemy_killed.connect(_on_enemy_killed)


func _level() -> AsciiLevel:
	return main.get("level") as AsciiLevel


func _player() -> Player:
	return main.get("player") as Player


## 새 장이 시작됨: 넋 인물을 세우고, 아직 안 본 이야기 지점을 모은 뒤 장 시작 대사를 띄운다
func begin_chapter(index: int) -> void:
	chapter = index
	_current = {}
	for npc in _npcs.values():
		if is_instance_valid(npc):
			npc.queue_free()
	_npcs.clear()
	_beats = []
	for beat: Dictionary in StoryScript.beats(index):
		if not SaveGame.story_seen(beat["id"]):
			_beats.append(beat)
	_first_kill_done = SaveGame.story_seen("first_soul")
	_spawn_npcs()
	var start := _take("start")
	if not start.is_empty():
		await get_tree().create_timer(START_DELAY, false).timeout
		if chapter == index:
			await _play(start)


func _spawn_npcs() -> void:
	var level := _level()
	var ids: Array = LevelCatalog.get_level(chapter).get("npcs", [])
	var spots: Array[Vector2] = level.npc_spots
	for i in mini(ids.size(), spots.size()):
		var id := StringName(ids[i])
		var beat := _beat_for_npc(id)
		# 미련을 풀고 떠난 넋은 다시 세우지 않는다 (뱃사공은 그대로 남아 있다)
		if beat.is_empty() and id != &"ferryman":
			continue
		var npc := StoryNpc.new()
		npc.id = id
		npc.position = spots[i]
		level.add_child(npc)
		_npcs[id] = npc


func _beat_for_npc(id: StringName) -> Dictionary:
	for beat: Dictionary in _beats:
		if StringName(beat.get("npc", "")) == id:
			return beat
	return {}


## trigger 종류의 첫 이야기 지점을 꺼낸다 (없으면 빈 사전)
func _take(trigger: String) -> Dictionary:
	for beat: Dictionary in _beats:
		if beat["trigger"] == trigger:
			_beats.erase(beat)
			return beat
	return {}


func _physics_process(_delta: float) -> void:
	if _beats.is_empty() or dialog.is_active():
		return
	var player := _player()
	if player == null or player.is_dead():
		return
	var ts := float(_level().tile_size)
	for beat: Dictionary in _beats.duplicate():
		match beat["trigger"]:
			"area":
				if player.global_position.x >= float(beat["col"]) * ts:
					_beats.erase(beat)
					_play(beat)
					return
			"whisper":
				var soul := _whisper_spot(int(beat["col"]))
				if soul != Vector2.INF and player.global_position.distance_to(soul) < WHISPER_DISTANCE:
					_beats.erase(beat)
					SaveGame.mark_story_seen(beat["id"])
					dialog.whisper(soul + Vector2(0, -74), beat["lines"])
			"npc", "checkpoint":
				var npc: StoryNpc = _npcs.get(StringName(beat.get("npc", "")))
				if npc == null:
					continue
				var distance := player.global_position.distance_to(npc.global_position + Vector2(0, -15))
				npc.beckon = distance < BECKON_DISTANCE
				# 석등에 걸린 넋(할머니)은 석등에 불이 켜질 때 말을 건다
				if beat["trigger"] == "npc" and distance < TALK_DISTANCE and player.is_on_floor():
					_beats.erase(beat)
					npc.beckon = false
					_play(beat)
					return


## 떠도는 넋('Y')이 서 있는 칸 (그 열에서 가장 가까운 것)
func _whisper_spot(col: int) -> Vector2:
	var ts := float(_level().tile_size)
	var best := Vector2.INF
	for feet in _level().decor_positions("Y"):
		if absf(feet.x - (col + 0.5) * ts) < ts * 0.6:
			best = feet
	return best


## 석등에 불이 켜짐: 그 석등에 걸린 이야기 지점이 있으면 (불이 붙는 모습을 다 보여 준 뒤) 띄운다
func _on_checkpoint_reached(spawn: Vector2) -> void:
	var ts := float(_level().tile_size)
	for beat: Dictionary in _beats:
		if beat["trigger"] == "checkpoint" and absf(spawn.x - (float(beat["col"]) + 0.5) * ts) < ts * 1.5:
			_beats.erase(beat)
			var npc: StoryNpc = _npcs.get(StringName(beat.get("npc", "")))
			if npc != null:
				npc.beckon = false
			# 불이 붙는 빛 고리(LevelLights.BURST_TIME)가 다 퍼진 뒤에 — 대화 중엔 게임이 멈춰 고리가 굳어 보이므로
			await get_tree().create_timer(LevelLights.BURST_TIME + 0.1, false).timeout
			await _play(beat)
			return


## 처음으로 풀려난 넋이 "고마워…" (제1장에서 한 번)
func _on_enemy_killed(_enemy: Node2D, pos: Vector2) -> void:
	if _first_kill_done or chapter != 0:
		return
	_first_kill_done = true
	SaveGame.mark_story_seen("first_soul")
	await get_tree().create_timer(0.5, false).timeout
	dialog.whisper(pos + Vector2(0, -44), [["넋", "고마워…"]], 2.0)


## 장 끝 문에 들어섬: 따라오던 넋들이 문으로 올라가고, 장 끝 대사가 있으면 띄운다 (메인이 끝나길 기다린다)
func play_exit() -> void:
	var beat := _take("exit")
	if not beat.is_empty():
		await get_tree().create_timer(0.4, false).timeout
		await _play(beat)


func _play(beat: Dictionary) -> void:
	SaveGame.mark_story_seen(beat["id"])
	_current = beat
	await dialog.play(beat["lines"])
	_current = {}


## 대사에 붙은 연출: 이야기 속 인물을 움직인다
func _on_line_started(_index: int, line: Array) -> void:
	if line.size() < 3 or _current.is_empty():
		return
	var npc: StoryNpc = _npcs.get(StringName(_current.get("npc", "")))
	if npc == null:
		return
	match StringName(line[2]):
		&"npc_ascend":
			trail.release(npc.body_position())
			npc.vanish()
		&"npc_follow":
			trail.add_soul(npc.body_position(), true)
			npc.vanish()
		&"pinwheel_fix":
			npc.pinwheel_fixed = true
		&"pinwheel_spin":
			npc.pinwheel_fixed = true
			npc.pinwheel_spinning = true
