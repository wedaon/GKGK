extends Node
## 타격감 확인용 연속 캡처 (렌더링이 필요하므로 --headless 없이, 고정 FPS 로 실행)
## 실행: godot --path . --fixed-fps 50 res://tests/punch_shots.tscn -- --out=<폴더> [--level=0] [--at=열] [--frames=45] [--line]
## --line: 그 적의 높이로 수평으로 쏜다 (같은 바닥에 줄지어 선 적들을 관통 → 여럿 처치)
## --wall: 적 대신 앞쪽 바닥을 쏜다 (총구 섬광·연기와 바닥 탄착 확인)
## 여우비를 그 열 근처 바닥에 세우고, 오른쪽 가장 가까운 적을 겨눠 한 발 쏜 뒤 매 프레임을 PNG 로 남긴다.
## 같은 높이에 적이 둘 이상 줄지어 있으면 관통으로 여럿 처치(임팩트 프레임)가 찍힌다.
## GIF 로 묶기: node ../spirit-sniper/tools/frames-gif.js <폴더> <out.gif>

const MAIN_SCENE := preload("res://scenes/main/main.tscn")

var _out := "user://punch_shots"
var _level := 0
var _col := 12.0
var _frames := 45
var _line := false
var _wall := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
		elif arg.begins_with("--level="):
			_level = int(arg.substr(8))
		elif arg.begins_with("--at="):
			_col = float(arg.substr(5))
		elif arg.begins_with("--frames="):
			_frames = int(arg.substr(9))
		elif arg == "--line":
			_line = true
		elif arg == "--wall":
			_wall = true
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.path = "user://shots_save.cfg"
	SaveGame.clear()
	var main := MAIN_SCENE.instantiate()
	main.start_level = _level
	main.story_enabled = false
	main.get_node("HUD").visible = false
	main.get_node("Overlay").visible = false  # 장 제목 카드가 가리지 않게
	add_child(main)
	var player := main.get_node("Player") as Player
	var level := main.get_node("Level") as AsciiLevel
	var camera := main.get_node("GameCamera") as GameCamera
	var feet := level.standing_spot_near((_col + 0.5) * level.tile_size)
	player.set_checkpoint_feet(feet)
	player.global_position = player.spawn_position
	player.rifle.use_aim_override = true
	camera.snap_to_target()
	for i in 40:
		await get_tree().process_frame
	# 오른쪽 가장 가까운 산 적
	var target: Enemy = null
	for enemy in level.enemies:
		if enemy.is_dead() or enemy.global_position.x < player.global_position.x:
			continue
		if target == null or enemy.global_position.x < target.global_position.x:
			target = enemy
	if target == null:
		push_error("오른쪽에 적이 없음")
		get_tree().quit(1)
		return
	player.rifle.aim_override = target.global_position
	for i in 6:
		await get_tree().process_frame
	await _shot(0)
	player.rifle.aim_override = target.global_position
	if _line:
		player.rifle.aim_override = Vector2(target.global_position.x + 600.0, target.global_position.y)
	if _wall:
		player.rifle.aim_override = player.global_position + Vector2(90.0, 40.0)
	for i in 2:  # 조준이 물리 틱에서 갱신된 뒤에 쏜다
		await get_tree().physics_frame
	var fired := player.rifle.try_fire()
	print("fired=", fired, " target=", target.kind, " at ", target.global_position)
	for i in range(1, _frames):
		await _shot(i)
	get_tree().quit()


func _shot(index: int) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(_out.path_join("f_%03d.png" % index))
