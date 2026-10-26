extends Node
## 이야기 화면 스크린샷 (렌더링이 필요하므로 --headless 없이 실행)
## 실행: godot --path . res://tests/story_shots.tscn -- --out=<저장 폴더> [--only=stage|game]
## 찍는 것: 이야기 무대(프롤로그 쓰담쓰담 · 사건 명부 · 엔딩 화관·떡·승천)와 게임 속 대화 장면
## (장 시작 · 떠도는 넋 혼잣말 · 따라오는 넋 · 할머니 넋과 석등 · 아이 넋 바람개비 · 나룻배 · 뱃사공 · 옥토끼).
## 실제 저장 파일은 건드리지 않는다 (테스트용 파일 사용).

const STAGE := preload("res://scenes/story/story.tscn")
const MAIN := preload("res://scenes/main/main.tscn")

var _out := "user://story_shots"
var _only := ""
## 지금 대화창에 떠 있는 대사 번호 (장면이 바뀌면 0부터)
var _line := -1
var _scene := -1


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
		elif arg.begins_with("--only="):
			_only = arg.substr(7)
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.path = "user://shots_save.cfg"
	Settings.path = "user://shots_settings.cfg"
	SaveGame.clear()
	if _only != "game":
		# 대사 번호 → [파일 이름, 대사가 다 나온 뒤 기다릴 프레임]
		await _stage([&"prologue", &"incident"], {
			&"prologue": {1: ["stage_01_soul_enter", 40], 3: ["stage_02_hand", 50], 4: ["stage_03_pat", 18], 7: ["stage_04_hurry", 20]},
			&"incident": {1: ["stage_05_empty", 60], 2: ["stage_06_ledger", 40]},
		})
		await _stage([&"ending", &"epilogue"], {
			&"ending": {0: ["stage_07_gather", 70], 1: ["stage_08_crown", 30], 10: ["stage_09_mochi", 40], 11: ["stage_10_rise", 110], 14: ["stage_11_pat_again", 18]},
		})
	if _only != "stage":
		await _game()
	SaveGame.clear()
	get_tree().quit()


# ───────────────────────────── 이야기 무대 ─────────────────────────────

func _stage(sequence: Array, wanted: Dictionary) -> void:
	SaveGame.pending = {"story": sequence}
	var stage: StoryStage = STAGE.instantiate()
	stage.leave_scene = false
	var done := [false]
	stage.finished.connect(func() -> void: done[0] = true)
	add_child(stage)
	_watch(stage.dialog)
	_scene = -1
	while not done[0]:
		await _typed(stage.dialog)
		if done[0] or not stage.dialog.is_active():
			await _frames(2)
			continue
		var id: StringName = sequence[clampi(_scene, 0, sequence.size() - 1)]
		var shots: Dictionary = wanted.get(id, {})
		if shots.has(_line):
			await _frames(int(shots[_line][1]))
			await _shot(String(shots[_line][0]))
		else:
			await _frames(6)
		await _tap(KEY_SPACE)
	stage.queue_free()
	await _frames(2)


# ───────────────────────────── 게임 속 ─────────────────────────────

func _game() -> void:
	var main: Node = MAIN.instantiate()
	main.set("return_to_title", false)
	main.set("story_enabled", true)  # 게임에서는 꺼 둠 — 이야기 화면을 찍을 때만 켠다
	(main.get_node("Level") as AsciiLevel).spawn_enemies = false  # 이야기 장면만 보이게 (적이 인물을 가리지 않게)
	add_child(main)
	var dialog: StoryDialog = main.get("dialog")
	_watch(dialog)
	var player: Player = main.get("player")
	player.rifle.use_aim_override = true
	# 제1장 시작: 제목 카드 위로 첫 대사
	await _typed(dialog, 600)
	await _frames(10)
	await _shot("game_01_ch1_start")
	await _finish(dialog)
	# 저격 언덕: 떠도는 넋의 혼잣말
	await _teleport(main, 42.5 * 32.0)
	await _frames(70)
	await _shot("game_02_whisper")
	# 풀린 넋이 졸졸 따라온다 (넋의 입구 평지)
	await _teleport(main, 6.5 * 32.0)
	for i in 3:
		GameEvents.enemy_killed.emit(player, player.global_position + Vector2(90 + i * 24, -20))
	Input.action_press(&"move_right")
	await _frames(55)
	Input.action_release(&"move_right")
	await _frames(12)
	await _shot("game_03_soul_trail")
	# 윗마당: 할머니 넋("…")과 꺼진 석등
	await _teleport(main, 105.5 * 32.0)
	await _frames(30)
	await _shot("game_04_grandma_beckon")
	# 석등에 불 → 할머니 이야기
	await _teleport(main, 109.5 * 32.0)
	await _typed(dialog, 300)
	await _frames(20)
	await _shot("game_05_grandma_talk")
	await _advance_to(dialog, 4)
	await _frames(70)
	await _shot("game_06_grandma_ascend")
	await _finish(dialog)
	# 제2장: 돌탑 강변의 아이 넋
	main.go_to_level(1)
	await _typed(dialog, 600)
	await _finish(dialog)
	await _teleport(main, 17.5 * 32.0)
	await _frames(30)
	await _shot("game_07_child_beckon")
	await _teleport(main, 20.5 * 32.0)
	await _typed(dialog, 300)
	await _advance_to(dialog, 4)
	await _frames(30)
	await _shot("game_08_pinwheel")
	await _finish(dialog)
	# 나루터: 묶여 있는 빈 나룻배
	await _teleport(main, 44.5 * 32.0)
	await _typed(dialog, 300)
	await _frames(10)
	await _shot("game_09_ferry_boat")
	await _finish(dialog)
	# 건너편 기슭: 두꺼비 뱃사공
	await _teleport(main, 124.5 * 32.0)
	await _frames(20)
	await _shot("game_10_ferryman_beckon")
	await _teleport(main, 126.5 * 32.0)
	await _typed(dialog, 300)
	await _frames(10)
	await _shot("game_11_ferryman_talk")
	await _finish(dialog)
	# 제3장: 혼불 계단에서 옥토끼의 목소리
	main.go_to_level(2)
	await _typed(dialog, 600)
	await _finish(dialog)
	await _teleport(main, 55.5 * 32.0)
	await _typed(dialog, 300)
	await _frames(10)
	await _shot("game_12_rabbit")
	await _finish(dialog)
	main.queue_free()
	get_tree().paused = false
	await _frames(2)


## 여우비를 x 근처 발판 위로 옮기고 카메라를 붙인다
func _teleport(main: Node, x: float) -> void:
	var level: AsciiLevel = main.get("level")
	var player: Player = main.get("player")
	var feet := level.standing_spot_near(x)
	player.global_position = feet - Vector2(0, 15)
	player.velocity = Vector2.ZERO
	player.rifle.aim_override = player.global_position + Vector2(300, -40)
	(main.get("game_camera") as GameCamera).snap_to_target()
	await _frames(3)


# ───────────────────────────── 도우미 ─────────────────────────────

func _watch(dialog: StoryDialog) -> void:
	dialog.line_started.connect(func(i: int, _l: Array) -> void:
		if i == 0:
			_scene += 1
		_line = i)


## 대화창이 뜨고 지금 대사가 다 나올 때까지
func _typed(dialog: StoryDialog, max_frames: int = 2400) -> void:
	for i in max_frames:
		if dialog.is_active() and not bool(dialog.get("_typing")):
			return
		await get_tree().process_frame


## index 번째 대사가 다 나올 때까지 넘긴다
func _advance_to(dialog: StoryDialog, index: int) -> void:
	for i in 40:
		await _typed(dialog, 300)
		if _line >= index or not dialog.is_active():
			return
		await _tap(KEY_SPACE)


## 대화를 끝까지 넘긴다
func _finish(dialog: StoryDialog) -> void:
	for i in 60:
		if not dialog.is_active():
			break
		await _tap(KEY_SPACE)
		await _frames(2)
	await _frames(4)


func _tap(key: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		ev.keycode = key
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await _frames(1)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(_out.path_join(shot_name + ".png"))
	print("saved ", shot_name)
