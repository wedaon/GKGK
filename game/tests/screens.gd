extends Node
## 레벨 모습 확인용 스크린샷 (렌더링이 필요하므로 --headless 없이 실행).
## 실행: godot --path . res://tests/screens.tscn -- --out=<저장 폴더> [--level=장 번호(0부터)] [--nohud] [--zoom=배율] [--at=x1,x2,...] [--anim=idle|run|shoot] [--aim=dx,dy] [--lift=px] [--hold=move_right:프레임수] [--hurt] [--fire[=쏜 뒤 기다릴 프레임 수]] [--sprites=res://폴더,칸크기[,배율]] [--wait=프레임수] [--no-variants]
## 플레이어를 각 x 좌표 근처의 서 있을 수 있는 바닥 위로 옮기고 카메라를 붙인 뒤 화면을 저장한다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")

var _out_dir := "user://screens"
var _xs: Array[float] = []
var _anim := &""
var _aim := Vector2(400, -20)
var _lift := 0.0
## 찍기 전에 누르고 있을 입력과 프레임 수 (달리는 모습 확인용)
var _hold := &""
var _hold_frames := 0
## 찍기 직전에 피해를 한 번 준다 (피격 모션 확인용)
var _hurt := false
## 찍기 직전에 한 발 쏜다 (발사 프레임 확인용)
var _fire := false
## 시험용 플레이어 그림 폴더와 칸 크기 (--sprites=res://폴더,96)
var _sprites := ""
var _sprite_cell := 96
## 시험 그림 1px 를 월드 몇 px 로 (--sprites=폴더,칸,배율 — 2 면 지형 타일과 같은 픽셀 크기)
var _sprite_scale := 1.0
## 자리를 잡은 뒤 더 기다릴 프레임 수 (펫이 앉거나 잠드는 모습 등)
var _wait := 30
var _fire_wait := 1
var _level_index := 0
var _no_hud := false
## 0 이면 게임 기본 줌. 작게 주면 넓게 본다 (맵 구성 확인용)
var _zoom := 0.0
## 외부 타일 팩 그림을 빼고 찍기 (--no-pack)
var _no_pack := false
## 찍기 전에 프레임 비용(처리 시간·그리기 호출 수)을 재서 출력
var _perf := false
## 비교용: 사후세계 장식·분위기 층을 끄고 찍는다
var _plain := false
## 비용 비교용으로 숨길 층들 (flora,ghosts,lights,river,glow,wisps,atmos,backdrop,back)
var _hide := PackedStringArray()
## 맵의 적을 켜고 찍는다 (게임 본편에서는 꺼 둠)
var _enemies := false
## 이야기(대화·넋 인물)를 켜고 찍는다 (기본은 꺼서 대화창 없이 맵만)
var _story := false
## 비교용: 지형 가운데·윗면·아랫면 변형 조각을 끄고 찍는다 (--no-variants)
var _no_variants := false


func _ready() -> void:
	# 실제 저장 파일(이어하기 자리·본 이야기)은 건드리지 않는다
	SaveGame.path = "user://shots_save.cfg"
	SaveGame.clear()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
		elif arg.begins_with("--at="):
			for part in arg.substr(5).split(","):
				_xs.append(float(part))
		elif arg.begins_with("--anim="):
			_anim = StringName(arg.substr(7))
		elif arg.begins_with("--aim="):
			var parts := arg.substr(6).split(",")
			_aim = Vector2(float(parts[0]), float(parts[1]))
		elif arg.begins_with("--hold="):
			var hold := arg.substr(7).split(":")
			_hold = StringName(hold[0])
			_hold_frames = int(hold[1]) if hold.size() > 1 else 12
		elif arg.begins_with("--fire"):
			_fire = true
			if arg.begins_with("--fire="):
				_fire_wait = int(arg.substr(7))
		elif arg.begins_with("--sprites="):
			var parts := arg.substr(10).split(",")
			_sprites = parts[0]
			_sprite_cell = int(parts[1]) if parts.size() > 1 else 96
			_sprite_scale = float(parts[2]) if parts.size() > 2 else 1.0
		elif arg.begins_with("--wait="):
			_wait = int(arg.substr(7))
		elif arg == "--hurt":
			_hurt = true
		elif arg.begins_with("--lift="):
			_lift = float(arg.substr(7))
		elif arg.begins_with("--level="):
			_level_index = int(arg.substr(8))
		elif arg == "--nohud":
			_no_hud = true
		elif arg.begins_with("--zoom="):
			_zoom = float(arg.substr(7))
		elif arg == "--perf":
			_perf = true
		elif arg == "--plain":
			_plain = true
		elif arg == "--enemies":
			_enemies = true
		elif arg == "--story":
			_story = true
		elif arg == "--no-pack":
			_no_pack = true
		elif arg == "--no-variants":
			_no_variants = true
		elif arg.begins_with("--hide="):
			_hide = arg.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var main := MAIN_SCENE.instantiate()
	main.start_level = _level_index
	main.story_enabled = _story
	if _enemies:
		(main.get_node("Level") as AsciiLevel).spawn_enemies = true
	if _no_variants:
		(main.get_node("Level") as AsciiLevel).center_variants = false
	if _no_pack:
		# 외부 타일 팩(Mine Tileset) 그림 없이: 지형은 코드로 그린 타일, 뒷벽 없음
		var bare := main.get_node("Level") as AsciiLevel
		bare.terrain_tileset = null
		bare.back_tileset = null
	if _plain:
		var plain_level := main.get_node("Level") as AsciiLevel
		plain_level.afterlife_dressing = false
		plain_level.spirit_glow = false
		main.get_node("Atmosphere").visible = false
	if _no_hud:
		main.get_node("HUD").visible = false
		main.get_node("Overlay").visible = false
	if _sprites != "":
		# 다른 그림을 시험해 볼 때: 플레이어 그림 폴더를 갈아 끼운다 (한 층짜리, 1그림 px = 배율만큼 월드 px)
		var trial := main.get_node("Player/Visual") as CharacterVisual
		trial.sprite_folder = _sprites
		trial.frame_size = _sprite_cell
		trial.scale = Vector2.ONE * _sprite_scale
		trial.sprite_offset = Vector2(0, 15.0 / _sprite_scale - _sprite_cell * 0.5)  # 칸 맨 아랫줄이 발 = 충돌체 바닥
		trial.smooth_filter = false
		trial.soft_joints = false
	add_child(main)
	var player := main.get_node("Player") as Player
	var level := main.get_node("Level") as AsciiLevel
	var camera := main.get_node("GameCamera") as GameCamera
	player.rifle.use_aim_override = true
	if not _hide.is_empty():
		_hide_layers(main)
	if _zoom > 0.0:
		camera.base_zoom = _zoom
		camera.fast_zoom = _zoom
		camera.set("_zoom_level", _zoom)
	if _xs.is_empty():
		_xs = [player.global_position.x]
	var index := 0
	for x in _xs:
		var feet := level.standing_spot_near(x)
		player.set_checkpoint_feet(feet)
		player.global_position = player.spawn_position
		player.velocity = Vector2.ZERO
		player.rifle.aim_override = player.global_position + _aim
		camera.snap_to_target()
		for i in _wait:
			await get_tree().process_frame
		if _lift > 0.0:
			# 공중 모습: 바닥에서 들어 올린 뒤 떨어지기 시작한 직후를 찍는다
			player.global_position.y -= _lift
			player.velocity = Vector2.ZERO
			for i in 6:
				await get_tree().process_frame
		if _hold != &"":
			Input.action_press(_hold)
			for i in _hold_frames:
				await get_tree().physics_frame
			player.rifle.aim_override = player.global_position + _aim
			await get_tree().process_frame
		if _fire:
			player.rifle.try_fire()
			await get_tree().physics_frame
			for i in _fire_wait:
				await get_tree().process_frame
		if _hurt:
			player.take_damage(1, Vector2.RIGHT)
			for i in 3:
				await get_tree().physics_frame
			for i in 3:  # 물리 틱에서 바뀐 모습이 실제로 그려질 때까지
				await get_tree().process_frame
		if _anim != &"":
			player.visual.play(_anim, true)
			for i in 4:
				await get_tree().process_frame
		if _perf:
			var process_ms := 0.0
			var draw_calls := 0.0
			var primitives := 0.0
			var frames := 120
			var start_us := Time.get_ticks_usec()
			for i in frames:
				await get_tree().process_frame
				process_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
				draw_calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
				primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			var frame_ms := (Time.get_ticks_usec() - start_us) / 1000.0 / frames
			print("perf x%d: 실제 프레임 %.2fms (%.0f FPS), 그리기 호출 %.0f, 도형 %.0f" % [int(x), frame_ms, 1000.0 / frame_ms, draw_calls / frames, primitives / frames])
		var image := get_viewport().get_texture().get_image()
		var path := _out_dir.path_join("screen_%02d_x%d.png" % [index, int(x)])
		image.save_png(path)
		print("saved ", path, " feet ", feet)
		if _hold != &"":
			Input.action_release(_hold)
		index += 1
	get_tree().quit()


func _hide_layers(main: Node) -> void:
	var level := main.get_node("Level") as AsciiLevel
	for child in level.get_children():
		var item := child as CanvasItem
		if item == null:
			continue
		var kind := ""
		if child is LevelFlora:
			kind = "ghosts" if (child as LevelFlora).souls.size() > 0 else "flora"
		elif child is LevelLights:
			kind = "lights"
		elif child is SpiritRiver:
			kind = "river"
		elif child is AsciiLevel.SpiritGlow:
			kind = "glow"
		elif child is AsciiLevel.SpiritWisps:
			kind = "wisps"
		elif child is AsciiLevel.BackWalls:
			kind = "back"
		if kind != "" and _hide.has(kind):
			item.visible = false
	if _hide.has("atmos"):
		main.get_node("Atmosphere").visible = false
	if _hide.has("backdrop"):
		main.get_node("Background").visible = false
