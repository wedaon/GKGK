extends Node
## 헤드리스 테스트 러너.
## 실행:  godot --headless --path . --fixed-fps 120 res://tests/test_runner.tscn
## --fixed-fps 120 → 매 프레임 정확히 1/120초 물리 1틱 (실시간과 무관, 결정적).
## 측정값을 함께 출력해 "통과" 판단의 근거를 남긴다. 실패가 있으면 종료 코드 1.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const ENEMY_SCENE := preload("res://scenes/enemies/enemy.tscn")
const DT := 1.0 / 120.0

var _passed := 0
var _failed := 0


func _ready() -> void:
	# 테스트는 실제 저장·설정 파일을 건드리지 않는다
	SaveGame.path = "user://test_save.cfg"
	SaveGame.clear()
	Settings.path = "user://test_settings.cfg"
	print("\n===== StateMachine =====")
	_test_state_machine()
	print("\n===== 스프라이트 로더 =====")
	_test_sprite_loader()
	print("\n===== 이동 (실제 물리) =====")
	await _test_idle_run()
	await _test_jump_heights()
	await _test_keyboard_jump()
	await _test_coyote(0.05, true)
	await _test_coyote(0.20, false)
	await _test_jump_buffer()
	print("\n===== 저격총 =====")
	await _test_snipe_kill_and_cooldown()
	await _test_wall_blocks_shot()
	await _test_point_blank_wall()
	await _test_pierce()
	await _test_impact_frame()
	print("\n===== 반동 이동 =====")
	await _test_recoil_ground_launch()
	await _test_recoil_air_horizontal()
	await _test_recoil_no_infinite_climb()
	await _test_recoil_no_stacking()
	print("\n===== 적 / HP =====")
	await _test_enemy_hit_and_iframes()
	await _test_enemy_telegraph_death_respawn()
	await _test_shoot_during_windup()
	await _test_checkpoint()
	await _test_kill_plane_and_safety()
	await _test_ledge_footing()
	print("\n===== 조준 자세 / 피격 모션 =====")
	await _test_rifle_follows_aim()
	await _test_hurt_motion()
	await _test_sprint_pose()
	await _test_soft_joints()
	print("
===== 영물 고양이 펫 =====")
	await _test_spirit_cat()
	print("\n===== 레벨 01 실제 점프 =====")
	await _test_level_jumps()
	print("\n===== 장(레벨) 구성 / 다리·강물·저승문 =====")
	await _test_catalog_levels()
	await _test_bridge_and_water()
	await _test_exit_gate()
	print("\n===== 적 5종 (픽셀 그림) =====")
	await _test_enemy_kinds()
	await _test_enemies_hold_ground()
	print("\n===== 제2장 삼도천 실제 점프 =====")
	await _test_level2_jumps()
	print("\n===== 제3장 저승문 실제 점프 =====")
	await _test_level3_jumps()
	print("\n===== 메인 씬 (실제 게임 화면 구성) =====")
	_teardown()
	await _test_main_scene()
	_teardown()
	print("\n===== 지형 타일 그림 =====")
	_test_terrain_tiles()
	print("\n===== 소리 / 저장 / 메뉴 =====")
	_test_audio_assets()
	await _test_audio_events()
	_test_save_roundtrip()
	await _test_settings_apply()
	await _test_continue_from_save()
	await _test_pause_menu()
	await _test_title_screen()
	print("\n===== 이야기 (대본 · 대화창 · 넋 행렬 · 넋 인물 · 이야기 무대) =====")
	_test_story_script()
	await _test_story_dialog()
	await _test_soul_trail()
	await _test_story_in_game()
	await _test_story_stage()
	SaveGame.clear()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	print("\n===== 결과: %d 통과 / %d 실패 =====" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, label: String, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("  [PASS] %s  %s" % [label, detail])
	else:
		_failed += 1
		print("  [FAIL] %s  %s" % [label, detail])


# ───────────────────────────── StateMachine ─────────────────────────────

class TestState:
	extends State
	var allowed: Array[StringName] = []
	var next: StringName = &""
	var entered := 0

	func get_allowed_transitions() -> Array[StringName]:
		return allowed

	func enter(_previous: StringName, _msg: Dictionary) -> void:
		entered += 1

	func physics_update(_delta: float) -> void:
		if next != &"":
			transition(next)


func _test_state_machine() -> void:
	var sm := StateMachine.new()
	sm.warn_on_reject = false
	var a := TestState.new()
	a.name = "A"
	a.allowed = [&"B"]
	var b := TestState.new()
	b.name = "B"
	b.allowed = [&"A"]
	sm.add_child(a)
	sm.add_child(b)
	add_child(sm)
	var rejects: Array[String] = []
	sm.transition_rejected.connect(func(_f: StringName, _t: StringName, reason: String) -> void: rejects.append(reason))
	sm.start(self, &"A")
	_check(sm.current_name() == &"A" and a.entered == 1, "시작 상태 진입", "current=%s" % sm.current_name())
	_check(not sm.transition_to(&"Nope"), "미등록 상태 전이 거부", str(rejects))
	_check(sm.transition_to(&"B") and sm.current_name() == &"B", "허용 전이 A→B")
	b.allowed = [&"Nope"]
	_check(not sm.transition_to(&"A"), "비허용 전이 거부 B→A", str(rejects.back()))
	b.allowed = [&"A"]
	a.next = &"B"
	b.next = &"A"
	var before := a.entered + b.entered
	sm.physics_update(DT)
	var switches := a.entered + b.entered - before
	_check(switches <= sm.max_transitions_per_frame, "핑퐁 전이 프레임당 한도", "전이 %d회 (한도 %d)" % [switches, sm.max_transitions_per_frame])
	sm.queue_free()


# ───────────────────────────── 스프라이트 로더 ─────────────────────────────

func _test_sprite_loader() -> void:
	var image := Image.create(48 * 6, 48, false, Image.FORMAT_RGBA8)
	var texture := ImageTexture.create_from_image(image)
	var frames := SpriteFrames.new()
	var count := SpriteSheetLoader.add_strip(frames, &"run", texture, 48, 12.0, true)
	var region := (frames.get_frame_texture(&"run", 3) as AtlasTexture).region
	_check(count == 6 and frames.get_frame_count(&"run") == 6 and region == Rect2(144, 0, 48, 48),
			"48px 가로 스트립 → 6프레임", "프레임 %d개, 4번째 영역 %s, fps %.0f" % [count, region, frames.get_animation_speed(&"run")])
	var empty := SpriteSheetLoader.build("res://assets/sprites/__없는_폴더__", {&"idle": {"fps": 8.0, "loop": true}}, 48)
	_check(empty.get_animation_names().is_empty(), "파일이 없으면 빈 애니메이션 (도형으로 대체)")
	# 조준 각도 구간 (수평에서 위로 +, 좌우는 대칭)
	var cases := [
		[Vector2(1, 0), Player.AimBand.LEVEL], [Vector2(-1, 0), Player.AimBand.LEVEL],
		[Vector2(1, -1), Player.AimBand.HIGH], [Vector2(-1, -1), Player.AimBand.HIGH],
		[Vector2(1, 1), Player.AimBand.LOW], [Vector2(-1, 1), Player.AimBand.LOW],
		[Vector2(1, -0.15), Player.AimBand.LEVEL], [Vector2(1, 0.2), Player.AimBand.LEVEL],
		[Vector2(1, -0.25), Player.AimBand.HIGH], [Vector2(1, 0.32), Player.AimBand.LOW],
	]
	var wrong := []
	for c in cases:
		var got := Player.aim_band(c[0])
		if got != c[1]:
			wrong.append("%s→%d(기대 %d)" % [c[0], got, c[1]])
	_check(wrong.is_empty(), "조준 각도 구간: 수평·위·아래, 좌우 대칭 (경계 +11° / -15°)", "틀린 경우 %s" % [wrong])
	# 경계 근처에서는 이미 들어간 구간에 머문다 (그림 떨림 방지)
	var near_high := Vector2.RIGHT.rotated(deg_to_rad(-12.0))  # 위로 12°
	var stays := Player.aim_band(near_high, Player.AimBand.LEVEL) == Player.AimBand.LEVEL \
			and Player.aim_band(near_high, Player.AimBand.HIGH) == Player.AimBand.HIGH \
			and Player.aim_band(near_high) == Player.AimBand.HIGH
	_check(stays, "조준 구간 경계 여유: 위 12°는 수평에서 오면 수평, 위에서 오면 위")
	var specs := Player.upper_animation_specs()
	_check(specs.has(&"aim") and specs.has(&"aim_high") and specs.has(&"shoot_low") and specs.has(&"hurt") and specs.size() == 7,
			"상체 애니메이션 목록: (aim, shoot) × 조준 구간 3개 + hurt", "%d개" % specs.size())
	# 상체와 총이 각도를 나눠 돈다: 그림 각도 + 상체 + 총 = 조준 각도, 구간이 바뀌어도 총열 방향은 이어진다
	var body_up := Player.upper_tilt_degrees(40.0, Player.AimBand.HIGH)
	var gun_up := Player.gun_tilt_degrees(40.0, Player.AimBand.HIGH, body_up)
	var edge_level := Player.upper_tilt_degrees(11.0, Player.AimBand.LEVEL)
	var edge_high := Player.upper_tilt_degrees(11.0, Player.AimBand.HIGH)
	var total_level := edge_level + Player.gun_tilt_degrees(11.0, Player.AimBand.LEVEL, edge_level)
	var total_high := 22.0 + edge_high + Player.gun_tilt_degrees(11.0, Player.AimBand.HIGH, edge_high)
	var body_down := Player.upper_tilt_degrees(-90.0, Player.AimBand.LOW)
	_check(is_equal_approx(22.0 + body_up + gun_up, 40.0) and is_equal_approx(total_level, total_high)
			and is_equal_approx(body_down, -Player.UPPER_TILT_LIMIT_DEG),
			"상체·총 회전량: 위 40° → 상체 +%.0f° 총 +%.0f°, 경계 11° 에서 양쪽 구간 총열 방향 같음, 수직 아래 상체 한계 %.0f°" % [body_up, gun_up, body_down])


# ───────────────────────────── 통합 테스트 헬퍼 ─────────────────────────────

var _level: AsciiLevel
var _player: Player


func _setup(rows: Array) -> void:
	_teardown()
	_level = AsciiLevel.new()
	_level.map_rows = PackedStringArray(rows)
	_level.enemy_scene = ENEMY_SCENE
	add_child(_level)
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	_player.set_checkpoint_feet(_level.player_spawn)
	_player.global_position = _player.spawn_position
	_player.kill_plane_y = _level.bounds.end.y + 300.0
	_player.rifle.use_aim_override = true
	_player.rifle.aim_override = _player.global_position + Vector2(100, 0)
	_player.state_machine.warn_on_reject = false
	await _ticks(20)  # 착지/안정화


func _teardown() -> void:
	for action in [&"move_left", &"move_right", &"jump", &"shoot"]:
		Input.action_release(action)
	# 바로 트리에서 빼서, 다음 맵·플레이어와 한 프레임이라도 겹쳐 서로 밀어내지 않게 한다
	if is_instance_valid(_player):
		if _player.get_parent() == self:
			remove_child(_player)
		_player.queue_free()
	if is_instance_valid(_level):
		if _level.get_parent() == self:
			remove_child(_level)
		_level.queue_free()


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _state() -> StringName:
	return _player.state_machine.current_name()


func _feet() -> float:
	return _player.global_position.y + 15.0


func _aim_and_fire(target: Vector2) -> bool:
	_player.rifle.aim_override = target
	await _ticks(1)  # 조준 방향 갱신
	return _player.rifle.try_fire()


# ───────────────────────────── 이동 ─────────────────────────────

const FLAT_MAP := [
	"####################",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..P...............#",
	"#########..........#",
	"#########..........#",
	"#########..........#",
	"#########..........#",
	"####################",
]


func _test_idle_run() -> void:
	await _setup(FLAT_MAP)
	_check(_state() == &"Idle" and _player.is_on_floor() and absf(_feet() - 224.0) < 1.0,
			"스폰 후 Idle·접지", "state=%s feet=%.2f (발판 224)" % [_state(), _feet()])
	Input.action_press(&"move_right")
	await _ticks(30)
	_check(_state() == &"Run" and absf(_player.velocity.x - _player.max_run_speed) < 1.0,
			"우측 이동 → Run, 최고속도 도달", "vx=%.1f (목표 %.0f)" % [_player.velocity.x, _player.max_run_speed])
	Input.action_release(&"move_right")
	await _ticks(20)
	_check(_state() == &"Idle" and is_zero_approx(_player.velocity.x), "입력 해제 → Idle 정지", "vx=%.2f" % _player.velocity.x)


func _measure_jump(hold: bool) -> float:
	await _setup(FLAT_MAP)
	var y0 := _player.global_position.y
	var min_y := y0
	_player.queue_jump()
	if hold:
		Input.action_press(&"jump")
	for i in 120:
		await _ticks(1)
		min_y = minf(min_y, _player.global_position.y)
		if _state() == &"Idle" or _state() == &"Run":
			break
	Input.action_release(&"jump")
	return y0 - min_y


func _test_jump_heights() -> void:
	var full := await _measure_jump(true)
	var target := 112.0
	_check(absf(full - target) / target < 0.06, "점프 유지 높이 ≈ jump_height", "측정 %.1fpx / 설정 %.0fpx" % [full, target])
	var tap := await _measure_jump(false)
	_check(tap < full * 0.6 and tap > 10.0, "짧게 누르면 낮은 점프 (점프 컷)", "탭 %.1fpx vs 유지 %.1fpx" % [tap, full])


func _test_keyboard_jump() -> void:
	await _setup(FLAT_MAP)
	Input.action_press(&"jump")
	await _ticks(2)
	_check(_state() == &"Jump" and _player.velocity.y < 0.0, "키 입력(just_pressed) 점프", "state=%s vy=%.0f" % [_state(), _player.velocity.y])
	Input.action_release(&"jump")


func _test_coyote(delay: float, expect_jump: bool) -> void:
	await _setup(FLAT_MAP)
	Input.action_press(&"move_right")
	for i in 150:
		await _ticks(1)
		if _state() == &"Fall":
			break
	await _ticks(int(round(delay / DT)))
	_player.queue_jump()
	await _ticks(1)
	var jumped := _state() == &"Jump" and _player.velocity.y < 0.0
	_check(jumped == expect_jump, "코요테 %.2fs 후 점프 → %s" % [delay, "성공" if expect_jump else "불가"],
			"state=%s vy=%.0f" % [_state(), _player.velocity.y])
	Input.action_release(&"move_right")


func _test_jump_buffer() -> void:
	await _setup(FLAT_MAP)
	var landed := {"count": 0}
	var on_land := func(_s: float) -> void: landed["count"] += 1
	GameEvents.player_landed.connect(on_land)
	Input.action_press(&"move_right")
	for i in 150:
		await _ticks(1)
		if _state() == &"Fall":
			break
	Input.action_release(&"move_right")
	await _ticks(int(round(0.15 / DT)))  # 코요테 만료
	var pressed_gap := -1.0
	for i in 120:
		if 352.0 - _feet() <= 24.0:
			pressed_gap = 352.0 - _feet()
			_player.queue_jump()
			break
		await _ticks(1)
	var jumped := false
	for i in 20:
		await _ticks(1)
		if landed["count"] > 0 and _state() == &"Jump" and _player.velocity.y < 0.0:
			jumped = true
			break
	_check(jumped, "점프 버퍼: 착지 %.1fpx 전 입력 → 착지 즉시 점프" % pressed_gap, "state=%s 착지 %d회" % [_state(), landed["count"]])
	GameEvents.player_landed.disconnect(on_land)


# ───────────────────────────── 저격총 ─────────────────────────────

const SNIPE_MAP := [
	"##############################",
	"#............................#",
	"#............................#",
	"#............................#",
	"#............................#",
	"#..P...................E.....#",
	"##############################",
]


func _test_snipe_kill_and_cooldown() -> void:
	await _setup(SNIPE_MAP)
	var enemy: Enemy = _level.enemies[0]
	var shot := {}
	_player.rifle.fired.connect(func(o: Vector2, h: Vector2, k: int) -> void: shot["hit"] = h; shot["kills"] = k)
	var distance := _player.global_position.distance_to(enemy.global_position)
	var fired := await _aim_and_fire(enemy.global_position)
	var recoil_vx := _player.velocity.x
	_check(fired and enemy.is_dead() and shot.get("kills", 0) == 1, "원거리 저격 명중 → 적 사망",
			"거리 %.0fpx, 탄착 %s" % [distance, shot.get("hit")])
	var slide := -_player.rifle.recoil_speed * _player.rifle.ground_recoil_scale * absf(_player.rifle.aim_direction.x)
	await _ticks(1)
	_check(absf(recoil_vx - slide) < 0.5 and _player.is_on_floor() and _state() != &"Jump",
			"땅에서 수평 사격 → 뒤로 미끄러짐만 (뜨지 않음)", "vx=%.1f (기대 %.1f), 상태 %s" % [recoil_vx, slide, _state()])
	var again := _player.rifle.try_fire()
	# 처치 히트스톱 동안은 게임 시간이 느려지므로(장전도 함께 멈춤) 배율이 적용된 게임 시간으로 잰다
	var bolt_ticks := 0
	var game_time := 0.0
	while not _player.rifle.can_fire() and bolt_ticks < 240:
		game_time += DT * Engine.time_scale
		await _ticks(1)
		bolt_ticks += 1
	_check(not again and absf(game_time - _player.rifle.cooldown) <= DT * 1.5, "볼트액션 장전 시간 (게임 시간)",
			"즉시 재사격=%s, 장전 %.3fs (설정 %.2fs), 실제 틱 %.3fs = 히트스톱 포함" % [again, game_time, _player.rifle.cooldown, bolt_ticks * DT])


const WALL_MAP := [
	"##############################",
	"#............................#",
	"#............................#",
	"#............................#",
	"#............#...............#",
	"#..P.........#.........E.....#",
	"##############################",
]


func _test_wall_blocks_shot() -> void:
	await _setup(WALL_MAP)
	var enemy: Enemy = _level.enemies[0]
	var shot := {}
	_player.rifle.fired.connect(func(_o: Vector2, h: Vector2, _k: int) -> void: shot["hit"] = h)
	await _aim_and_fire(enemy.global_position)
	var hit: Vector2 = shot.get("hit", Vector2.INF)
	var wall_face := float(String(WALL_MAP[5]).find("#", 1) * 32)  # 맵 문자열에서 기둥 왼쪽 면 계산
	_check(not enemy.is_dead() and absf(hit.x - wall_face) < 0.5, "벽 뒤 적은 맞지 않음 (탄이 벽에서 멈춤)",
			"적 생존=%s, 탄착 x=%.1f (벽면 %.0f)" % [not enemy.is_dead(), hit.x, wall_face])


const POINT_BLANK_MAP := [
	"#################",
	"#...............#",
	"#...............#",
	"#..P#..E........#",
	"#################",
]


func _test_point_blank_wall() -> void:
	await _setup(POINT_BLANK_MAP)
	var enemy: Enemy = _level.enemies[0]
	var muzzle_x := _player.rifle.shoulder_position().x + _player.rifle.barrel_length
	var shot := {}
	_player.rifle.fired.connect(func(_o: Vector2, h: Vector2, _k: int) -> void: shot["hit"] = h)
	await _aim_and_fire(enemy.global_position)
	var hit: Vector2 = shot.get("hit", Vector2.INF)
	_check(not enemy.is_dead() and absf(hit.x - 128.0) < 0.5, "총구가 벽 속이어도 벽 관통 없음",
			"총구 x=%.0f (벽 128~160 내부), 탄착 x=%.1f, 적 생존=%s" % [muzzle_x, hit.x, not enemy.is_dead()])


const PIERCE_MAP := [
	"##############################",
	"#............................#",
	"#............................#",
	"#............................#",
	"#..P...........E.E.E.E.......#",
	"##############################",
]
const PIERCE_WALL_MAP := [
	"##############################",
	"#............................#",
	"#............................#",
	"#............................#",
	"#..P...........E.E.#.E.......#",
	"##############################",
]


func _test_pierce() -> void:
	await _setup(PIERCE_MAP)
	var enemies := _level.enemies
	var shot := {}
	_player.rifle.fired.connect(func(_o: Vector2, h: Vector2, k: int) -> void: shot["hit"] = h; shot["kills"] = k)
	# 쏘기 전 미리보기(X 표식 대상)가 실제로 맞을 적과 같아야 한다
	_player.rifle.aim_override = enemies[3].global_position
	await _ticks(1)
	var preview := _player.rifle.sight_targets.duplicate()
	var same: bool = preview.size() == 3 and preview[0] == enemies[0] and preview[1] == enemies[1] and preview[2] == enemies[2]
	_check(same, "조준 미리보기: 맞을 적 %d명 X 표식" % preview.size(), "미리보기 %d명 (맨 뒤 4번째 제외)" % preview.size())
	var multi := {"count": 0}
	var on_multi := func(c: int, _p: Vector2) -> void: multi["count"] = c
	GameEvents.multi_kill.connect(on_multi)
	await _aim_and_fire(enemies[3].global_position)
	GameEvents.multi_kill.disconnect(on_multi)
	_check(multi["count"] == 3, "다중 처치 이벤트 (임팩트 프레임 신호)", "multi_kill(%d)" % multi["count"])
	var states := PackedStringArray()
	for enemy in enemies:
		states.append("사망" if enemy.is_dead() else "생존")
	var hit: Vector2 = shot.get("hit", Vector2.INF)
	_check(shot.get("kills", 0) == _player.rifle.max_targets and enemies[2].is_dead() and not enemies[3].is_dead()
			and absf(hit.x - (enemies[2].global_position.x - Enemy.HALF_SIZE.x)) < 1.0,
			"일렬 4명 저격 → 최대 %d명 관통 처치" % _player.rifle.max_targets,
			"처치 %d명, 적 상태 [%s], 탄착 x=%.0f (3번째 적)" % [shot.get("kills", 0), ", ".join(states), hit.x])

	await _setup(PIERCE_WALL_MAP)
	enemies = _level.enemies
	var shot2 := {}
	_player.rifle.fired.connect(func(_o: Vector2, h: Vector2, k: int) -> void: shot2["hit"] = h; shot2["kills"] = k)
	await _aim_and_fire(enemies[2].global_position)
	var hit2: Vector2 = shot2.get("hit", Vector2.INF)
	var wall_face := float(String(PIERCE_WALL_MAP[4]).find("#", 1) * 32)
	_check(shot2.get("kills", 0) == 2 and not enemies[2].is_dead() and absf(hit2.x - wall_face) < 0.5,
			"관통 중에도 벽에서는 멈춤", "처치 %d명, 벽 뒤 적 생존=%s, 탄착 x=%.0f (벽면 %.0f)" % [
				shot2.get("kills", 0), not enemies[2].is_dead(), hit2.x, wall_face])


const FX_SCRIPT := preload("res://scripts/fx/fx_director.gd")


func _test_impact_frame() -> void:
	await _setup(PIERCE_MAP)
	var fx := FX_SCRIPT.new() as Node2D
	add_child(fx)
	fx.set(&"_player", _player)  # 메인 씬에서는 player_path 로 연결된다
	GameEvents.multi_kill.emit(3, _player.global_position)
	await _ticks(1)
	var during := _player.modulate
	var enemy_during := (_level.enemies[0] as CanvasItem).modulate
	await get_tree().create_timer(0.2, true, false, true).timeout
	await _ticks(1)
	var silhouette: Color = FX_SCRIPT.SILHOUETTE
	_check(during == silhouette and enemy_during == silhouette and _player.modulate == Color.WHITE,
			"임팩트 프레임: 캐릭터 짙은 실루엣(달빛 배경) → 원래대로 복구", "도중 %s / 후 %s" % [during, _player.modulate])
	# 처치/사격/반동/착지 이펙트가 오류 없이 생성·정리되는지 (스모크 테스트)
	GameEvents.enemy_killed.emit(_level.enemies[0], Vector2(300, 100))
	GameEvents.shot_fired.emit(Vector2(100, 100), Vector2(400, 100), false)
	GameEvents.recoil_launched.emit(Vector2(0, -520))
	GameEvents.player_landed.emit(600.0)
	await _ticks(12)
	var spawned := fx.get_child_count()
	await _ticks(90)
	_check(spawned > 1 and fx.get_child_count() <= 1, "이펙트 생성 후 자동 정리",
			"생성 직후 노드 %d개 → 0.75초 후 %d개 (임팩트 배경 1개만 남음)" % [spawned, fx.get_child_count()])
	fx.queue_free()


# ───────────────────────────── 반동 이동 ─────────────────────────────

func _aim_down() -> void:
	_player.rifle.aim_override = _player.global_position + Vector2(0, 200)


func _test_recoil_ground_launch() -> void:
	await _setup(FLAT_MAP)
	var y0 := _player.global_position.y
	_aim_down()
	await _ticks(1)
	_player.rifle.try_fire()
	var vy := _player.velocity.y
	var min_y := y0
	for i in 120:
		await _ticks(1)
		min_y = minf(min_y, _player.global_position.y)
		if i > 5 and _player.is_on_floor():
			break
	var height := y0 - min_y
	var expected := pow(_player.rifle.recoil_speed, 2) / (2.0 * _player.gravity)  # h = v²/2g
	_check(absf(vy + _player.rifle.recoil_speed) < 0.5 and absf(height - expected) / expected < 0.06,
			"땅에서 아래로 사격 → 반동 점프", "vy=%.0f, 높이 %.1fpx (이론 v²/2g = %.1fpx)" % [vy, height, expected])


func _test_recoil_air_horizontal() -> void:
	await _setup(FLAT_MAP)
	_player.queue_jump()
	Input.action_press(&"jump")
	for i in 90:
		await _ticks(1)
		if _state() == &"Fall":
			break
	Input.action_release(&"jump")
	_player.rifle.aim_override = _player.global_position + Vector2(-300, 0)  # 왼쪽을 쏘면 오른쪽으로
	await _ticks(1)
	_player.rifle.try_fire()
	var vx := _player.velocity.x
	await _ticks(int(round(0.2 / DT)))
	var vx_later := _player.velocity.x
	_check(absf(vx - _player.rifle.recoil_speed) < 2.0, "공중에서 수평 사격 → 반대 방향 가속", "vx=%.1f (반동 %.0f)" % [vx, _player.rifle.recoil_speed])
	_check(vx_later > _player.max_run_speed, "입력 없이도 가속 모멘텀 유지", "0.2초 후 vx=%.0f (달리기 최고 %.0f)" % [vx_later, _player.max_run_speed])


## 횟수 제한 없이 장전이 끝날 때마다 아래로 쏴도, 장전 시간 동안 떨어지는 높이가 반동 높이보다 커서
## 결국 내려온다(무한 상승/정지 비행 불가)는 것을 실측한다.
const TALL_MAP := [
	"####################",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..P...............#",
	"####################",
]


func _test_recoil_no_infinite_climb() -> void:
	await _setup(TALL_MAP)
	var rifle := _player.rifle
	var floor_y := _player.global_position.y
	# 점프 정점에서 첫 공중 사격 → 이후 장전될 때마다 계속 아래로 사격
	_player.queue_jump()
	Input.action_press(&"jump")
	for i in 90:
		await _ticks(1)
		if _state() == &"Fall":
			break
	Input.action_release(&"jump")
	var heights: Array[float] = []
	var falling_reset := true
	for shot in 20:
		while not rifle.can_fire():
			_aim_down()
			await _ticks(1)
		if _player.is_on_floor():
			break
		_aim_down()
		await _ticks(1)
		if _player.is_on_floor():
			break
		heights.append(floor_y - _player.global_position.y)
		var vy_before := _player.velocity.y
		rifle.try_fire()
		if vy_before > 0.0:
			falling_reset = falling_reset and absf(_player.velocity.y + rifle.recoil_speed) < 0.5
	var descending := heights.size() >= 2
	for i in range(1, heights.size()):
		descending = descending and heights[i] < heights[i - 1]
	var text := PackedStringArray()
	for h in heights:
		text.append("%.0f" % h)
	_check(descending, "장전 %.2fs: 아래로 연사해도 계속 못 올라감" % rifle.cooldown,
			"공중 사격 %d발, 사격 시점 높이 %spx → 착지" % [heights.size(), " → ".join(text)])
	_check(falling_reset, "낙하 중 아래로 쏘면 낙하 속도를 지우고 확실히 튕김", "튕김 속도 %.0f" % rifle.recoil_speed)


func _test_recoil_no_stacking() -> void:
	await _setup(FLAT_MAP)
	_player.queue_jump()
	Input.action_press(&"jump")
	await _ticks(2)
	_aim_down()
	await _ticks(1)
	var before := _player.velocity.y
	_player.rifle.try_fire()
	var after := _player.velocity.y
	Input.action_release(&"jump")
	_check(before < -_player.rifle.recoil_speed and absf(after - before) < 0.01,
			"점프 상승 중 아래로 사격 → 속도가 겹쳐 쌓이지 않음", "vy %.0f → %.0f (이미 반동 %.0f 보다 빠름)" % [before, after, _player.rifle.recoil_speed])


# ───────────────────────────── 적 / HP ─────────────────────────────

const CAT_SCENE := preload("res://scenes/pet/spirit_cat.tscn")


func _spawn_cat() -> SpiritCat:
	var cat := CAT_SCENE.instantiate() as SpiritCat
	_level.add_child(cat)  # 레벨과 함께 정리된다
	cat.player = _player
	_player.respawned.connect(func() -> void: cat.teleport_to_player(false))
	return cat


## 따라오기, 멀어지면 순간이동, 쉬면 앉았다 잠들기, 적이 가까우면 하악질, 게임 판정과 부딪히지 않음
func _test_spirit_cat() -> void:
	await _setup(FLAT_MAP)
	var cat := _spawn_cat()
	await _ticks(5)
	var start_gap := cat.global_position.distance_to(_player.global_position)
	_check(cat.collision_layer == 0 and start_gap < 50.0 and cat.is_on_floor(), "펫: 플레이어 곁 바닥에 나타남 (충돌 레이어 없음)", "거리 %.0fpx" % start_gap)
	Input.action_press(&"move_right")
	await _ticks(60)
	Input.action_release(&"move_right")
	var behind := _player.global_position.x - cat.global_position.x
	_check(behind > 0.0 and behind < 140.0 and cat.facing == 1, "펫: 달리는 플레이어 뒤를 따라감", "플레이어 뒤 %.0fpx, 방향 %d" % [behind, cat.facing])
	_player.global_position.x -= 200.0  # 반대쪽으로 멀리 (계단 아래 낮은 바닥과 섞이지 않게 평지 안에서)
	cat.global_position = Vector2(_player.global_position.x + 600.0, _player.global_position.y)
	await _ticks(3)
	_check(cat.global_position.distance_to(_player.global_position) < 60.0, "펫: 너무 멀어지면 플레이어 곁으로 순간이동",
			"거리 %.0fpx" % cat.global_position.distance_to(_player.global_position))
	cat.sit_after = 0.2
	cat.sleep_after = 0.5
	# 멈춘 뒤 차례로 무엇을 하는지 기록 (앉기가 잠들기보다 먼저 나와야 한다)
	var seen: Array[StringName] = []
	for i in 150:
		await _ticks(1)
		var now := cat.pose
		if seen.is_empty() or seen.back() != now:
			seen.append(now)
	var sitting: StringName = &"sit" if seen.has(&"sit") else &"-"
	var sleeping: StringName = seen.back()
	if seen.has(&"sit") and seen.find(&"sit") > seen.find(&"sleep") and seen.has(&"sleep"):
		sitting = &"늦음"
	_check(sitting == &"sit" and sleeping == &"sleep", "펫: 쉬면 앉았다가 잠듦", "%s → %s" % [sitting, sleeping])
	await _setup(ATTACK_MAP)
	cat = _spawn_cat()
	_player.global_position.x += 120.0  # 적(10번째 칸) 가까이
	await _ticks(10)
	_check(cat.hissing and cat.pose == &"hiss", "펫: 적이 가까우면 하악질", "하악질=%s, 자세 %s" % [cat.hissing, cat.pose])
	# 플레이어가 뛰어오르면 떠서 따라오고, 내려서면 그 뒤 바닥에 내려앉는다
	await _setup(FLAT_MAP)
	cat = _spawn_cat()
	await _ticks(5)
	_player.queue_jump()
	var floated := false
	var worst_gap := 0.0
	for i in 50:
		await _ticks(1)
		if cat.floating:
			floated = true
			if i > 30:
				worst_gap = maxf(worst_gap, cat.global_position.distance_to(_player.global_position))
	_check(floated and worst_gap < 60.0, "펫: 플레이어가 공중에 뜨면 떠서 곁을 따라옴", "떠오름=%s, 플레이어와 최대 거리 %.0fpx" % [floated, worst_gap])
	for i in 240:
		await _ticks(1)
		if not cat.floating and cat.is_on_floor():
			break
	_check(not cat.floating and cat.is_on_floor() and cat.collision_mask == 1, "펫: 플레이어가 내려서면 바닥에 내려앉아 다시 걸음",
			"떠 있음=%s, 바닥=%s" % [cat.floating, cat.is_on_floor()])


const ATTACK_MAP := [
	"####################",
	"#..................#",
	"#..................#",
	"#..................#",
	"#..P......E........#",
	"####################",
]


func _test_enemy_hit_and_iframes() -> void:
	await _setup(ATTACK_MAP)
	var enemy: Enemy = _level.enemies[0]
	var windup_tick := -1
	var hit_tick := -1
	var alert_on_spot := -1.0
	for i in 600:
		await _ticks(1)
		if alert_on_spot < 0.0 and enemy.state == Enemy.EnemyState.CHASE:
			alert_on_spot = enemy.alert_time
		if windup_tick < 0 and enemy.state == Enemy.EnemyState.WINDUP:
			windup_tick = i
		if _player.hp < _player.max_hp:
			hit_tick = i
			break
	var telegraph := (hit_tick - windup_tick) * DT
	_check(alert_on_spot > 0.0, "플레이어 발견 → 머리 위 '!' 표시", "발견 순간 남은 표시 시간 %.2fs" % alert_on_spot)
	_check(windup_tick >= 0 and hit_tick > windup_tick and absf(telegraph - enemy.windup_time) <= DT * 1.5,
			"적 접근 → 예비 동작 → 공격 명중", "예비 동작 %.3fs (설정 %.2fs)" % [telegraph, enemy.windup_time])
	_check(_player.hp == _player.max_hp - enemy.attack_damage and _state() == &"Hurt" and _player.is_invulnerable(),
			"피격 → HP 감소 + 경직(Hurt) + 무적", "HP %d/%d, 상태 %s, 무적 %.2fs" % [_player.hp, _player.max_hp, _state(), _player.invulnerable_timer])
	_check(signf(_player.velocity.x) == signf(_player.global_position.x - enemy.global_position.x),
			"맞은 반대 방향으로 넉백", "vx=%.0f (적 x=%.0f, 플레이어 x=%.0f)" % [_player.velocity.x, enemy.global_position.x, _player.global_position.x])
	var hp_before := _player.hp
	var again := _player.take_damage(1, Vector2.LEFT)
	_check(not again and _player.hp == hp_before, "무적 중 추가 피해 무시", "HP %d 유지" % _player.hp)
	await _ticks(int(round((_player.invulnerable_time + 0.05) / DT)))
	_check(not _player.is_invulnerable() and _state() != &"Hurt", "무적·경직 종료", "상태 %s" % _state())


func _test_enemy_telegraph_death_respawn() -> void:
	await _setup(ATTACK_MAP)
	var enemy: Enemy = _level.enemies[0]
	_player.hp = 1  # 마지막 한 칸에서 맞으면 사망
	for i in 600:
		await _ticks(1)
		if _player.is_dead():
			break
	_check(_player.is_dead() and _player.hp == 0, "HP 1 에서 피격 → 사망", "사망 수 %d" % _player.deaths)
	var moved_from_spawn := enemy.global_position.distance_to(enemy.spawn_position)
	# 리스폰 이벤트 순간의 적 상태 기록 (레벨의 reset_enemies 가 먼저 연결되어 있어 그 직후 시점)
	var at_respawn := {}
	var on_respawn := func() -> void:
		at_respawn["state"] = enemy.state
		at_respawn["dist"] = enemy.global_position.distance_to(enemy.spawn_position)
	GameEvents.player_respawned.connect(on_respawn)
	var respawn_ticks := 0
	while _player.is_dead() and respawn_ticks < 240:
		await _ticks(1)
		respawn_ticks += 1
	await _ticks(1)
	GameEvents.player_respawned.disconnect(on_respawn)
	_check(_state() == &"Idle" and _player.global_position.distance_to(_player.spawn_position) < 1.0 and _player.hp == _player.max_hp,
			"사망 후 리스폰 (HP 회복)", "%.3fs 후 Idle, 위치 %s, HP %d/%d" % [respawn_ticks * DT, _player.global_position, _player.hp, _player.max_hp])
	_check(at_respawn.get("state", -1) == Enemy.EnemyState.PATROL and float(at_respawn.get("dist", INF)) < 0.5,
			"리스폰 시 적도 시작 위치로 리셋", "적이 %.0fpx 이동 → 리스폰 순간 스폰 거리 %.2fpx, 상태 %s" % [
				moved_from_spawn, at_respawn.get("dist", INF), Enemy.EnemyState.keys()[at_respawn.get("state", 0)]])


func _test_shoot_during_windup() -> void:
	await _setup(ATTACK_MAP)
	var enemy: Enemy = _level.enemies[0]
	for i in 600:
		await _ticks(1)
		if enemy.state == Enemy.EnemyState.WINDUP:
			break
	var reacted_at := enemy.state_time + DT  # _aim_and_fire 가 조준 갱신에 1틱을 쓴 뒤 쏜다
	var fired := await _aim_and_fire(enemy.global_position)
	await _ticks(int(round(0.6 / DT)))
	_check(fired and enemy.is_dead() and _player.hp == _player.max_hp, "예비 동작 중 사격 → 피해 없음",
			"예비 동작 %.3fs 시점 사격, 적 사망=%s, HP %d/%d" % [reacted_at, enemy.is_dead(), _player.hp, _player.max_hp])


const CHECK_MAP := [
	"####################",
	"#..................#",
	"#..................#",
	"#..P.....C.........#",
	"####################",
]


func _test_checkpoint() -> void:
	await _setup(CHECK_MAP)
	var start := _player.spawn_position
	var reached := {"n": 0}
	var on_reached := func(_p: Vector2) -> void: reached["n"] += 1
	GameEvents.checkpoint_reached.connect(on_reached)
	Input.action_press(&"move_right")
	await _ticks(90)
	Input.action_release(&"move_right")
	GameEvents.checkpoint_reached.disconnect(on_reached)
	_check(reached["n"] == 1, "체크포인트 활성화 알림 1회 (같은 깃발 재통과 시 중복 없음)", "알림 %d회" % reached["n"])
	var checkpoint := _player.spawn_position
	_player.die()
	for i in 240:
		await _ticks(1)
		if not _player.is_dead():
			break
	_check(checkpoint.distance_to(Vector2(304, 113)) < 0.5 and _player.global_position.distance_to(checkpoint) < 1.0,
			"체크포인트 통과 → 사망 시 그곳에서 리스폰", "시작 %s → 체크포인트 %s, 리스폰 위치 %s" % [start, checkpoint, _player.global_position])


func _test_kill_plane_and_safety() -> void:
	await _setup(FLAT_MAP)
	var safe := _player.global_position  # 서 있던 발판
	_player.global_position = Vector2(400.0, _player.kill_plane_y + 50.0)
	await _ticks(1)
	_check(not _player.is_dead() and _player.hp == _player.max_hp - _player.pit_damage and _player.global_position.distance_to(safe) < 1.0,
			"구덩이 → HP -%d, 직전 발판으로 복귀" % _player.pit_damage, "HP %d/%d, 위치 %s (발판 %s)" % [_player.hp, _player.max_hp, _player.global_position, safe])
	_player.hp = _player.pit_damage  # 남은 HP 로는 못 버티는 경우
	_player.global_position = Vector2(400.0, _player.kill_plane_y + 50.0)
	await _ticks(1)
	var died := _player.is_dead()
	for i in 240:
		await _ticks(1)
		if not _player.is_dead():
			break
	_check(died and _player.global_position.distance_to(_player.spawn_position) < 1.0 and _player.hp == _player.max_hp,
			"HP 가 바닥나는 추락 → 사망 → 체크포인트 리스폰", "사망=%s, 위치 %s, HP %d" % [died, _player.global_position, _player.hp])
	_player.velocity = Vector2(NAN, 0.0)
	await _ticks(1)
	_check(_player.velocity.is_finite() and _player.global_position.is_finite(), "NaN 속도 → 정제", "v=%s" % _player.velocity)
	_check(not _player.state_machine.transition_to(&"Dead"), "Idle → Dead 일반 전이 거부 (die() 의 강제 전이만 허용)")


# ───────────────────────────── 레벨 01 실제 점프 ─────────────────────────────
# 실제 맵(적만 지움)에서 가장 어려운 점프를 진짜 입력으로 해 보고 어디에 착지하는지 본다.
# 맵을 고치면 이 검사가 "끝까지 갈 수 있는지" 를 지켜 준다.

## 발판 끝에 한쪽 발만 걸친 자리는 '구덩이에서 돌아올 자리'로 기억하지 않는다 (돌아오자마자 다시 떨어지는 버그 방지)
func _test_ledge_footing() -> void:
	await _setup(FLAT_MAP)
	var safe: Vector2 = _player._last_safe_position
	var edge := 9.0 * 32.0  # FLAT_MAP 발판의 오른쪽 끝
	_player.global_position.x = edge + 8.0  # 몸 가운데가 끝에서 8px 밖: 왼발 3px 만 걸침
	await _ticks(3)
	var hanging := _player.is_on_floor() and not _player.has_full_footing()
	var kept: Vector2 = _player._last_safe_position
	_check(hanging and kept.distance_to(safe) < 1.0, "발판 끝에 걸친 자리는 복귀 지점으로 기억하지 않음",
			"걸침=%s, 복귀 지점 %s (그대로여야 %s)" % [hanging, kept, safe])
	_player.global_position = Vector2(400.0, _player.kill_plane_y + 50.0)
	await _ticks(2)
	_check(_player.has_full_footing() and _player.is_on_floor(), "구덩이 복귀 후 두 발 모두 바닥 위",
			"위치 %s, 바닥=%s" % [_player.global_position, _player.is_on_floor()])


# ───────────────────────────── 조준 자세 / 피격 모션 ─────────────────────────────

## 상체(와 위 조준에서는 총)가 돌아 총열이 조준 방향과 나란해지는지 (위 90° ~ 아래 70° 범위), 총구도 같이 움직이는지
func _test_rifle_follows_aim() -> void:
	await _setup(FLAT_MAP)
	var visual := _player.visual
	if not visual.has_upper:
		await _test_whole_body_aim()
		return
	var worst := 0.0
	var muzzle_y := {}
	for deg: float in [-90.0, -60.0, -30.0, -8.0, 0.0, 22.0, 50.0, 75.0, 90.0]:
		_player.rifle.aim_override = _player.rifle.shoulder_position() + Vector2.RIGHT.rotated(deg_to_rad(-deg)) * 300.0
		await _ticks(2)
		var barrel := float(Player.AIM_ART_DEG[_player._aim_band]) - rad_to_deg(visual.get_upper_tilt() + visual.get_gun_tilt())
		worst = maxf(worst, absf(barrel - deg))
		muzzle_y[deg] = _player.rifle.muzzle_position().y - _player.global_position.y
	_check(visual.has_upper and worst < 0.5, "상체·총 회전: 총열이 조준 방향을 따라감 (발밑 90° ~ 머리 위 90°)", "최대 오차 %.2f°" % worst)
	_check(muzzle_y[50.0] < muzzle_y[0.0] - 10.0 and muzzle_y[-60.0] > muzzle_y[0.0] + 10.0, "총구 위치도 상체와 함께 이동",
			"총구 높이: 위 50° %.1f / 수평 %.1f / 아래 60° %.1f" % [muzzle_y[50.0], muzzle_y[0.0], muzzle_y[-60.0]])
	# 머리 위 조준: 상체는 한계(22°)까지만 젖혀지고 나머지는 총이 돈다. 지금 자세 = 마지막으로 겨눈 위 90°
	var body_tilt := -rad_to_deg(visual.get_upper_tilt())
	var gun_tilt := -rad_to_deg(visual.get_gun_tilt())
	_check(visual.is_gun_separate() and is_equal_approx(body_tilt, Player.UPPER_TILT_LIMIT_DEG) and is_equal_approx(gun_tilt, Player.GUN_TILT_LIMIT_DEG)
			and muzzle_y[90.0] < muzzle_y[50.0], "머리 위 90° 조준: 상체는 %.0f° 만 젖혀지고 총이 %.0f° 더 섬" % [body_tilt, gun_tilt],
			"총구 높이: 위 90° %.1f / 위 50° %.1f" % [muzzle_y[90.0], muzzle_y[50.0]])
	_check(muzzle_y[-90.0] > muzzle_y[-60.0], "발밑 90° 조준: 총구가 아래 60° 때보다 더 내려감",
			"총구 높이: 아래 90° %.1f / 아래 60° %.1f" % [muzzle_y[-90.0], muzzle_y[-60.0]])
	# 달릴 때: 상체가 가는 쪽으로 숙이고 걸음에 맞춰 들썩여도, 총열은 조준 방향 그대로
	_player.rifle.aim_override = _player.global_position + Vector2(400.0, -4.0)
	Input.action_press(&"move_right")
	var lean_seen := 0.0
	var run_worst := 0.0
	for i in 40:
		await _ticks(1)
		_player.rifle.aim_override = _player.global_position + Vector2(400.0, -4.0)
		if _state() == &"Run":
			lean_seen = maxf(lean_seen, rad_to_deg(visual.get_upper_tilt()))
			var run_barrel := -rad_to_deg(visual.get_upper_tilt() + visual.get_gun_tilt())
			run_worst = maxf(run_worst, absf(run_barrel - Player.aim_degrees(_player.rifle.aim_direction)))
	Input.action_release(&"move_right")
	_check(lean_seen > 3.0 and run_worst < 1.5, "달릴 때 상체가 앞으로 숙여도 총열은 조준 방향 유지", "숙임 %.1f°, 총열 오차 최대 %.2f°" % [lean_seen, run_worst])
	await _ticks(30)
	# 왼쪽을 볼 때도 같은 각도 규칙 (몸만 뒤집힘)
	_player.rifle.aim_override = _player.rifle.shoulder_position() + Vector2.LEFT.rotated(deg_to_rad(30.0)) * 300.0
	await _ticks(2)
	var left_barrel := float(Player.AIM_ART_DEG[_player._aim_band]) - rad_to_deg(visual.get_upper_tilt() + visual.get_gun_tilt())
	var left_muzzle := _player.rifle.muzzle_position() - _player.global_position
	_check(_player.facing == -1 and absf(left_barrel - 30.0) < 0.5 and left_muzzle.x < -20.0 and left_muzzle.y < muzzle_y[0.0],
			"왼쪽 위 30° 조준: 몸이 뒤집히고 총구가 왼쪽 위로", "총열 %.1f°, 총구 %s" % [left_barrel, left_muzzle])


## 부드러운 관절 셰이더가 붙어 있고, 지금 자세(상체·총 각도, 프레임 영역)를 그대로 전달받는지.
## 픽셀 그림 캐릭터는 셰이더로 휘면 픽셀이 일그러지므로 관절 셰이더를 끈다 → 그때는 셰이더가 없어야 한다.
func _test_soft_joints() -> void:
	await _setup(FLAT_MAP)
	var visual := _player.visual
	if not visual.has_upper:
		_check(visual.sprite.material == null, "온몸 한 장 그림: 상체 층·관절 셰이더 없음 (픽셀이 휘지 않음)", "셰이더 %s" % visual.sprite.material)
		return
	if not visual.soft_joints:
		_check(visual.upper_sprite.material == null, "픽셀 캐릭터: 관절 셰이더 꺼짐 (픽셀이 휘지 않음)", "셰이더 %s" % visual.upper_sprite.material)
		return
	_player.rifle.aim_override = _player.rifle.shoulder_position() + Vector2.RIGHT.rotated(deg_to_rad(-70.0)) * 300.0
	await _ticks(3)
	await get_tree().process_frame
	var material := visual.upper_sprite.material as ShaderMaterial
	var ok := material != null
	var detail := "셰이더 없음"
	if ok:
		var body: float = material.get_shader_parameter(&"body_tilt")
		var gun: float = material.get_shader_parameter(&"gun_tilt")
		var rect: Vector4 = material.get_shader_parameter(&"frame_rect")
		var hip: Vector2 = material.get_shader_parameter(&"hip")
		ok = is_equal_approx(body, visual.get_upper_tilt()) and is_equal_approx(gun, visual.get_gun_tilt()) and body < -0.3 and gun < -0.4 and is_equal_approx(rect.z, 1.0) and hip == Vector2(188, 298)
		detail = "상체 %.1f° 총 %.1f°, 프레임 영역 %s, 골반 %s" % [rad_to_deg(body), rad_to_deg(gun), rect, hip]
	_check(ok, "부드러운 관절: 셰이더가 지금 자세를 전달받음 (위 70° 조준)", detail)


func _test_hurt_motion() -> void:
	await _setup(FLAT_MAP)
	var visual := _player.visual
	_player.take_damage(1, Vector2.RIGHT)
	await _ticks(2)
	if not visual.has_upper:
		var hurt_pose := visual.sprite.animation == &"hurt" and visual.modulate.g < 0.8
		await _ticks(60)
		var aim_pose := String(visual.sprite.animation).begins_with("aim") and visual.modulate.g > 0.99
		_check(hurt_pose and aim_pose, "피격 모션(온몸 그림): 피격 그림 + 붉은 번쩍임 → 조준 자세로 복귀", "피격 직후=%s, 0.5초 뒤 복귀=%s" % [hurt_pose, aim_pose])
		return
	var flinch := visual.upper_sprite.animation == &"hurt" and visual.get_upper_tilt() < -0.1 and visual.modulate.g < 0.8
	await _ticks(60)
	var back := String(visual.upper_sprite.animation).begins_with("aim") and visual.modulate.g > 0.99
	_check(flinch and back, "피격 모션: 찡그린 얼굴 + 뒤로 젖힘 + 붉은 번쩍임 → 조준 자세로 복귀", "피격 직후=%s, 0.5초 뒤 복귀=%s" % [flinch, back])


const LEVEL_FILE := "res://levels/level_01.txt"
const TILE := 32.0


func _level_rows_without_enemies(path: String = LEVEL_FILE) -> Array:
	var rows := []
	var file := FileAccess.open(path, FileAccess.READ)
	while file != null and not file.eof_reached():
		var line := file.get_line().strip_edges(false, true)
		if line == "---":
			break  # 아래는 뒤 격자(뒷벽 그림)
		if not line.is_empty():
			for letter in EnemyKinds.letters():
				line = line.replace(letter, ".")
			rows.append(line)
	return rows


## start_col 의 발판(highest=가장 높은 발판)에서 오른쪽으로 달리다 takeoff_col 가장자리 직전에 점프(끝까지 유지)
func _jump_probe(start_col: int, highest: bool, takeoff_col: int) -> Dictionary:
	var feet := _level.standing_spot_near((start_col + 0.5) * TILE, highest)
	_player.set_checkpoint_feet(feet)
	_player.global_position = _player.spawn_position
	_player.velocity = Vector2.ZERO
	_player.hp = _player.max_hp
	await _ticks(10)
	var hp0 := _player.hp
	Input.action_press(&"move_right")
	for i in 400:
		await _ticks(1)
		if _player.global_position.x >= takeoff_col * TILE - 6.0:
			break
	_player.queue_jump()
	Input.action_press(&"jump")
	for i in 120:
		await _ticks(1)
		if _state() == &"Fall":
			break
	Input.action_release(&"jump")
	for i in 300:
		await _ticks(1)
		if _player.is_on_floor():
			break
	Input.action_release(&"move_right")
	await _ticks(30)
	return {"x": _player.global_position.x, "feet": _feet(), "floor": _player.is_on_floor(), "hurt": _player.hp < hp0}


func _test_level_jumps() -> void:
	await _setup(_level_rows_without_enemies())
	# [이름, 출발 열, 높은 발판에서 출발?, 도약 열(가장자리), 착지 열 범위, 착지 발 높이 행]
	var probes := [
		["골짜기 바닥 → 디딤돌 (2칸 위)", 49, false, 51, [52, 55], 21],
		["디딤돌 → 디딤돌 (2칸 위)", 52, true, 56, [57, 60], 19],
		["다리 끊긴 곳 (4칸 틈)", 65, false, 67, [71, 84], 19],
		["망루 1단 (2칸 위)", 86, false, 88, [89, 91], 19],
		["망루 2단 (3칸 위)", 89, true, 92, [93, 95], 16],
		["망루 3단 (3칸 위)", 93, true, 96, [97, 100], 13],
		["마지막 구덩이 (3칸 틈 + 2칸 위)", 102, false, 105, [108, 118], 19],
	]
	var half_width := 11.0  # 플레이어 충돌체 22px 의 절반 — 몸이 발판에 걸쳐 있으면 서 있는 것
	for p in probes:
		var r: Dictionary = await _jump_probe(p[1], p[2], p[3])
		var range_cols: Array = p[4]
		var left: float = range_cols[0] * TILE - half_width
		var right: float = (range_cols[1] + 1) * TILE + half_width
		var ok: bool = r["floor"] and not r["hurt"] and r["x"] > left and r["x"] < right and absf(r["feet"] - p[5] * TILE) < 1.0
		_check(ok, "레벨 01: " + p[0], "착지 x %.0f (목표 발판 %.0f~%.0f), 발 %.0f (목표 %.0f), 피해=%s" % [r["x"], left, right, r["feet"], p[5] * TILE, r["hurt"]])


## 탐색기 목록: [이름, 출발 열, 높은 발판에서 출발?, 도약 열(가장자리), 착지 열 범위, 착지 발 높이 행]
func _run_probes(label: String, probes: Array) -> void:
	var half_width := 11.0
	for p in probes:
		var r: Dictionary = await _jump_probe(p[1], p[2], p[3])
		var range_cols: Array = p[4]
		var left: float = range_cols[0] * TILE - half_width
		var right: float = (range_cols[1] + 1) * TILE + half_width
		var ok: bool = r["floor"] and not r["hurt"] and r["x"] > left and r["x"] < right and absf(r["feet"] - p[5] * TILE) < 1.0
		_check(ok, label + ": " + p[0], "착지 x %.0f (목표 발판 %.0f~%.0f), 발 %.0f (목표 %.0f), 피해=%s" % [r["x"], left, right, r["feet"], p[5] * TILE, r["hurt"]])


# ───────────────────────────── 장(레벨) 구성 ─────────────────────────────

## 장 목록의 맵 파일이 모두 규칙대로 읽히고, 시작점·저승문 1개·체크포인트 2개 이상이 있는지
func _test_catalog_levels() -> void:
	for i in LevelCatalog.count():
		var info := LevelCatalog.get_level(i)
		var level := AsciiLevel.new()
		level.map_file = info["file"]
		add_child(level)
		var ok := level.player_spawn != Vector2.ZERO and level.exits.size() == 1 and level.checkpoint_count() >= 2 \
			and level.bounds.size.x > 2000.0 and LevelCatalog.area_name(i, 0) != ""
		_check(ok, "%s %s: 맵 파일 읽힘, 시작점·저승문·체크포인트" % [info["chapter"], info["title"]],
			"시작 %s, 저승문 %d개, 체크포인트 %d개, 크기 %s" % [level.player_spawn, level.exits.size(), level.checkpoint_count(), level.bounds.size])
		remove_child(level)
		level.free()


const BRIDGE_MAP := [
	"##############",
	"#............#",
	"#............#",
	"#..P.........#",
	"####======...#",
	"#~~~~~~~~~~~~#",
	"#~~~~~~~~~~~~#",
	"##############",
]


## 다리('=')는 밟고 설 수 있고, 강물('~')은 그냥 지나쳐 떨어진다 (물은 그림일 뿐)
func _test_bridge_and_water() -> void:
	await _setup(BRIDGE_MAP)
	var on_bridge := _player.is_on_floor() and absf(_feet() - 4.0 * TILE) < 1.0
	var bridge_feet := _feet()
	_player.global_position = Vector2(11.5 * TILE, 2.0 * TILE)
	_player.velocity = Vector2.ZERO
	await _ticks(90)
	var sank := _player.is_on_floor() and absf(_feet() - 7.0 * TILE) < 1.0
	_check(on_bridge and sank, "다리 위엔 서고, 강물 칸은 통과해 바닥까지 떨어짐",
		"다리 위 발 %.0f (목표 %.0f), 물 칸에서 떨어진 발 %.0f (목표 %.0f)" % [bridge_feet, 4.0 * TILE, _feet(), 7.0 * TILE])


const EXIT_MAP := [
	"################",
	"#..............#",
	"#..............#",
	"#.P.......X....#",
	"################",
]


## 저승문 안으로 들어서면 다음 장 신호가 정확히 한 번 (지나갔다 돌아와도 다시 안 울림)
func _test_exit_gate() -> void:
	await _setup(EXIT_MAP)
	var count := [0]
	var on_exit := func() -> void: count[0] += 1
	GameEvents.level_exit_reached.connect(on_exit)
	var before: int = count[0]
	Input.action_press(&"move_right")
	for i in 240:
		await _ticks(1)
		if _player.global_position.x > 13.0 * TILE:
			break
	Input.action_release(&"move_right")
	var after_pass: int = count[0]
	Input.action_press(&"move_left")
	await _ticks(60)
	Input.action_release(&"move_left")
	Input.action_press(&"move_right")
	await _ticks(60)
	Input.action_release(&"move_right")
	GameEvents.level_exit_reached.disconnect(on_exit)
	_check(before == 0 and after_pass == 1 and count[0] == 1, "저승문에 들어서면 다음 장 신호 1번",
		"문 앞 %d번 → 통과 후 %d번 → 되돌아왔다 다시 지나간 뒤 %d번" % [before, after_pass, count[0]])


func _test_level2_jumps() -> void:
	await _setup(_level_rows_without_enemies("res://levels/level_02.txt"))
	await _run_probes("제2장", [
		["개울 (3칸 틈)", 12, false, 14, [17, 23], 21],
		["나루터 끝 → 징검돌 (4칸 틈)", 50, true, 53, [57, 60], 21],
		["징검돌 → 징검돌 (3칸 틈 + 1칸 위)", 59, true, 61, [64, 68], 20],
		["징검돌 → 징검돌 (3칸 틈, 1칸 아래)", 67, true, 69, [72, 76], 21],
		["징검돌 → 섬 (3칸 틈 + 1칸 위)", 75, true, 77, [80, 86], 20],
		["섬 → 다리 머리 (2칸 위)", 84, true, 86, [87, 98], 18],
		["부서진 다리 (3칸 틈)", 97, true, 99, [102, 109], 18],
		["부서진 다리 (4칸 틈)", 108, true, 110, [114, 125], 18],
	])


func _test_level3_jumps() -> void:
	await _setup(_level_rows_without_enemies("res://levels/level_03.txt"))
	await _run_probes("제3장", [
		["도리이 계단 틈 (3칸 + 1칸 위)", 23, true, 25, [28, 33], 25],
		["두 번째 틈 (3칸 + 1칸 위)", 42, true, 44, [47, 52], 22],
		["혼불 계단 1 (2칸 위)", 51, true, 53, [54, 57], 20],
		["혼불 계단 2 (3칸 위)", 56, true, 58, [59, 61], 17],
		["혼불 계단 3 (2칸 위)", 60, true, 62, [63, 66], 15],
		["혼불 계단 4 (3칸 위)", 65, true, 67, [68, 70], 12],
		["혼불 계단 5 (2칸 위)", 69, true, 71, [72, 75], 10],
		["떠 있는 발판 (3칸 틈)", 74, true, 76, [79, 84], 10],
		["문 앞 마당 (1칸 틈 + 2칸 위)", 83, true, 85, [86, 95], 8],
	])


## 지형·뒷벽 타일 그림: 가운데 조각과 변형 조각에 빈 픽셀이 없고(맵에 구멍 방지), 변형의 가장자리 줄이
## 기본 가운데 조각과 같아 이음새가 없는지. 변형은 정한 비율대로 나오고 옆 칸끼리 몰리지 않는지.
func _test_terrain_tiles() -> void:
	var pieces := [Vector2i(1, 2), Vector2i(4, 2), Vector2i(5, 2), Vector2i(4, 3), Vector2i(5, 3)]
	# 메인 씬이 실제로 쓰는 타일 그림을 검사한다 (그림을 바꿔도 테스트가 따라감)
	var main_level := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	var used: Array[Texture2D] = [(main_level.get_node("Level") as AsciiLevel).terrain_tileset, (main_level.get_node("Level") as AsciiLevel).back_tileset]
	main_level.free()
	for texture in used:
		var path := texture.resource_path
		var image := texture.get_image()
		var t := image.get_width() / 6
		var holes := 0
		var seams := 0
		for piece in pieces:
			for y in t:
				for x in t:
					var color := image.get_pixel(piece.x * t + x, piece.y * t + y)
					if color.a < 1.0:
						holes += 1
					if (x == 0 or y == 0 or x == t - 1 or y == t - 1) and color != image.get_pixel(t + x, 2 * t + y):
						seams += 1
		_check(holes == 0 and seams == 0, "%s 가운데·변형 조각" % path.get_file(),
			"(빈 픽셀 %d, 기본과 다른 가장자리 픽셀 %d)" % [holes, seams])
	var level := AsciiLevel.new()
	var counts := {}
	var cells := 0
	var pairs := 0
	for r in range(-14, 46):
		for c in 150:
			var piece: Vector2i = level._center_variant(c, r)
			counts[piece] = counts.get(piece, 0) + 1
			cells += 1
			if piece != Vector2i(1, 2) and level._center_variant(c + 1, r) != Vector2i(1, 2):
				pairs += 1
	level.free()
	var base := float(counts.get(Vector2i(1, 2), 0)) / cells
	var all_kinds := pieces.all(func(p: Vector2i) -> bool: return counts.get(p, 0) > 0)
	var pair_rate := float(pairs) / cells
	_check(all_kinds and absf(base - 0.84) < 0.02 and pair_rate < 0.04, "변형 조각 비율",
		"(기본 %.1f%%, 큰 돌 %d · 혼불 구슬 %d · 발자국 %d · 반짝임 %d / %d칸, 옆 칸도 변형 %.1f%% — 기대 약 2.6%%)" % [
			base * 100.0, counts.get(Vector2i(4, 2), 0), counts.get(Vector2i(5, 2), 0),
			counts.get(Vector2i(4, 3), 0), counts.get(Vector2i(5, 3), 0), cells, pair_rate * 100.0])


## 메인 씬이 실제로 열리고(배경·분위기·제목 카드 스크립트 포함), 세 장을 차례로 갈아 끼울 수 있는지
func _test_main_scene() -> void:
	var main: Node = load("res://scenes/main/main.tscn").instantiate()
	main.set("return_to_title", false)  # 끝맺음 뒤 타이틀 대신 제1장으로 (씬이 바뀌면 테스트도 사라지므로)
	main.set("story_enabled", false)  # 장 넘김만 본다 (이야기 대화는 따로 검사)
	add_child(main)
	await _ticks(10)
	var details := PackedStringArray()
	var ok: bool = main.get("level") is AsciiLevel and main.get("backdrop") is ShrineBackdrop and main.get("title_card") is TitleCard
	for i in LevelCatalog.count():
		main.go_to_level(i)
		await _ticks(5)
		var level: AsciiLevel = main.get("level")
		var player: Player = main.get("player")
		var info := LevelCatalog.get_level(i)
		var at_spawn := player.global_position.distance_to(level.player_spawn) < 40.0
		var themed: bool = main.get("backdrop").theme == info["theme"]
		ok = ok and level.map_file == info["file"] and level.exits.size() == 1 and at_spawn and themed
		details.append("%s: 맵 %s, 시작점 %s, 배경 %s" % [info["chapter"], level.map_file.get_file(), at_spawn, main.get("backdrop").theme])
	_check(ok, "메인 씬: 스크립트 모두 열림 + 세 장 차례로 불러오기", ", ".join(details))
	# 저승문 → 화면이 어두워졌다가 다음 장 (제1장 → 제2장)
	main.go_to_level(0)
	await _ticks(5)
	GameEvents.level_exit_reached.emit()
	var faded := 0.0
	for i in 150:
		await _ticks(1)
		faded = maxf(faded, (main.get("fader") as ColorRect).color.a)
	var after_gate: int = main.get("level_index")
	# 마지막 장의 문 → 끝맺음 카드 → 제1장으로
	main.go_to_level(LevelCatalog.count() - 1)
	await _ticks(5)
	GameEvents.level_exit_reached.emit()
	var ending_seen := false
	for i in 1100:
		await _ticks(1)
		var card: TitleCard = main.get("title_card")
		if card.is_showing() and card._title.text == "— 끝 —":
			ending_seen = true
		if ending_seen and int(main.get("level_index")) == 0:
			break
	await _ticks(120)
	var back_to_first: bool = int(main.get("level_index")) == 0 and (main.get("level") as AsciiLevel).map_file == LevelCatalog.get_level(0)["file"]
	var cleared := (main.get("fader") as ColorRect).color.a < 0.05
	_check(faded > 0.99 and after_gate == 1 and ending_seen and back_to_first and cleared,
		"장 넘김: 저승문 → 어두워졌다 다음 장, 마지막 문 → 끝맺음 카드 → 제1장",
		"가장 어두울 때 %.2f, 문 지난 뒤 장 %d, 끝맺음 카드 %s, 제1장 복귀 %s, 화면 밝아짐 %s" % [faded, after_gate, ending_seen, back_to_first, cleared])
	remove_child(main)
	main.free()


## 적 5종: 맵 글자대로 생기고, 각자 그림(대기·이동·공격·사망)과 충돌체 크기를 쓰며, 바닥에 서고, 저격 한 발에 죽는지
func _test_enemy_kinds() -> void:
	for kind in EnemyKinds.KINDS:
		var letter: String = EnemyKinds.KINDS[kind]["letter"]
		await _setup([
			"##################",
			"#................#",
			"#................#",
			"#................#",
			"#..P........%s....#" % letter,
			"##################",
		])
		await _ticks(30)
		var ok := _level.enemies.size() == 1
		var detail := "적 %d마리" % _level.enemies.size()
		if ok:
			var enemy: Enemy = _level.enemies[0]
			var half := EnemyKinds.half_size(kind)
			var box := (enemy.get_node("CollisionShape2D") as CollisionShape2D).shape as RectangleShape2D
			var anims := true
			for anim in [&"idle", &"walk", &"attack", &"death"]:
				anims = anims and enemy.visual.has_animation(anim)
			var feet := enemy.global_position.y + half.y
			ok = enemy.kind == kind and enemy.visual.has_sprites and anims and box.size == half * 2.0 \
				and enemy.is_on_floor() and absf(feet - 5.0 * TILE) < 1.0
			enemy.take_hit(Vector2.RIGHT)
			await _ticks(2)
			ok = ok and enemy.is_dead() and enemy.visual.sprite.animation == &"death"
			detail = "종류 %s, 그림 %s(4동작 %s), 충돌체 %s, 발 %.0f (바닥 %.0f), 사망 동작 %s" % [
				enemy.kind, enemy.visual.has_sprites, anims, box.size, feet, 5.0 * TILE, enemy.visual.sprite.animation]
		_check(ok, "적 '%s' %s: 맵 글자로 생성, 그림·크기 적용, 바닥에 섬, 저격 한 발에 사망" % [letter, EnemyKinds.KINDS[kind]["name"]], detail)


## 실제 세 장에 놓인 적들이 5초 동안 순찰해도 자기 발판 위에 머무는지 (강물·허공으로 떨어지거나 벽에 끼지 않는지)
func _test_enemies_hold_ground() -> void:
	for i in LevelCatalog.count():
		var info := LevelCatalog.get_level(i)
		var rows := []
		var file := FileAccess.open(info["file"], FileAccess.READ)
		while file != null and not file.eof_reached():
			var line := file.get_line().strip_edges(false, true)
			if line == "---":
				break
			if not line.is_empty():
				rows.append(line)
		await _setup(rows)
		var starts := {}
		for enemy in _level.enemies:
			starts[enemy] = enemy.global_position.y
		await _ticks(600)
		var bad := PackedStringArray()
		for enemy in _level.enemies:
			var dy := absf(enemy.global_position.y - float(starts[enemy]))
			if enemy.is_dead() or not enemy.is_on_floor() or dy > 2.0:
				bad.append("%s(%.0f,%.0f) 바닥=%s 높이차 %.0f" % [enemy.kind, enemy.global_position.x, enemy.global_position.y, enemy.is_on_floor(), dy])
		_check(_level.enemies.size() > 0 and bad.is_empty(), "%s %s: 적 %d마리가 5초 순찰 뒤에도 제 발판 위" % [info["chapter"], info["title"], _level.enemies.size()],
			"문제: " + (", ".join(bad) if not bad.is_empty() else "없음"))


## 바라보는 쪽으로 달리면 온몸 질주 그림(상체 층 숨김), 쏘는 순간 조준 자세로, 반대로 달리면(뒷걸음) 조준 자세 그대로
func _test_sprint_pose() -> void:
	await _setup(FLAT_MAP)
	var visual := _player.visual
	if not visual.has_upper:
		# 온몸 그림: 앞으로 달리든 뒷걸음질이든 달리기 그림, 멈추면 조준 자세
		_player.rifle.aim_override = _player.global_position + Vector2(400, 0)
		Input.action_press(&"move_right")
		await _ticks(30)
		var forward := visual.sprite.animation == &"run"
		Input.action_release(&"move_right")
		_player.rifle.aim_override = _player.global_position + Vector2(400, 0)
		Input.action_press(&"move_left")
		await _ticks(20)
		var backward := visual.sprite.animation == &"run" and _player.facing == 1
		Input.action_release(&"move_left")
		await _ticks(40)
		var stand := String(visual.sprite.animation).begins_with("aim")
		_check(forward and backward and stand, "온몸 그림: 달리면(뒷걸음 포함) 달리기 그림, 멈추면 조준 자세",
				"앞=%s 뒤=%s 멈춤=%s (%s)" % [forward, backward, stand, visual.sprite.animation])
		return
	if not visual.has_animation(&"sprint"):
		# 질주 그림이 없으면(지금): 달려도 상체·총 그림이 그대로 보여야 한다
		_player.rifle.aim_override = _player.global_position + Vector2(400, 0)
		Input.action_press(&"move_right")
		await _ticks(30)
		var ok := visual.is_upper_visible() and visual.sprite.animation == &"run"
		Input.action_release(&"move_right")
		_check(ok, "질주 그림 없음: 달려도 조준 자세(상체·총) 그대로", "상체 보임 %s, 하체 %s" % [visual.is_upper_visible(), visual.sprite.animation])
		return
	_player.rifle.aim_override = _player.global_position + Vector2(400, 0)
	Input.action_press(&"move_right")
	await _ticks(30)
	_player.rifle.aim_override = _player.global_position + Vector2(400, 0)
	await _ticks(2)
	var sprint := visual.sprite.animation == &"sprint" and not visual.is_upper_visible()
	_player.rifle.cooldown_left = 0.0
	_player.rifle.try_fire()
	await _ticks(2)
	var aim_on_shot := visual.is_upper_visible() and visual.sprite.animation == &"run"
	Input.action_release(&"move_right")
	await _ticks(40)
	_player.rifle.aim_override = _player.global_position + Vector2(400, 0)
	Input.action_press(&"move_left")
	await _ticks(20)
	var backpedal := visual.is_upper_visible() and visual.sprite.animation == &"run"
	Input.action_release(&"move_left")
	_check(sprint and aim_on_shot and backpedal, "질주 그림: 보는 쪽으로 달리면 온몸 질주, 쏘면 조준 자세, 뒷걸음은 조준 자세",
		"질주 %s, 쏜 순간 조준 %s, 뒷걸음 조준 %s" % [sprint, aim_on_shot, backpedal])


## 온몸 한 장 그림: 조준 각도마다 가장 가까운 조준 그림(5방향)이 나오고, 총구가 그 그림의 총구를 따라가는지
func _test_whole_body_aim() -> void:
	var visual := _player.visual
	var wrong := PackedStringArray()
	var muzzle_y := {}
	var worst := 0.0
	for deg: float in [-90.0, -60.0, -40.0, -20.0, -8.0, 0.0, 15.0, 30.0, 50.0, 75.0, 90.0]:
		_player.rifle.aim_override = _player.rifle.shoulder_position() + Vector2.RIGHT.rotated(deg_to_rad(-deg)) * 300.0
		await _ticks(2)
		var index := Player.whole_aim_index(deg)
		var expected: StringName = Player.WHOLE_AIM_ANIMATIONS[index]
		if visual.sprite.animation != expected:
			wrong.append("%.0f°→%s" % [deg, visual.sprite.animation])
		if absf(deg) <= 56.0:
			worst = maxf(worst, absf((index - 2) * 22.5 - deg))
		muzzle_y[deg] = _player.rifle.muzzle_position().y - _player.global_position.y
	_check(wrong.is_empty() and worst <= 11.25 + 0.01, "온몸 그림: 조준 각도에 가장 가까운 조준 그림 (그림 총열과 조준 차이 최대 %.1f°)" % worst,
			"틀림: %s" % (", ".join(wrong) if not wrong.is_empty() else "없음"))
	_check(muzzle_y[50.0] < muzzle_y[0.0] - 10.0 and muzzle_y[-60.0] > muzzle_y[0.0] + 10.0, "온몸 그림: 총구가 그림의 총구를 따라 오르내림",
			"총구 높이: 위 50° %.1f / 수평 %.1f / 아래 60° %.1f" % [muzzle_y[50.0], muzzle_y[0.0], muzzle_y[-60.0]])
	_player.rifle.aim_override = _player.rifle.shoulder_position() + Vector2.LEFT.rotated(deg_to_rad(30.0)) * 300.0
	await _ticks(2)
	var left_muzzle := _player.rifle.muzzle_position() - _player.global_position
	_check(_player.facing == -1 and left_muzzle.x < -20.0 and left_muzzle.y < muzzle_y[0.0], "온몸 그림: 왼쪽 위 30° 조준 → 몸이 뒤집히고 총구가 왼쪽 위로",
			"총구 %s (%s)" % [left_muzzle, visual.sprite.animation])


# ───────────────────────────── 소리 / 저장 / 메뉴 ─────────────────────────────

## 효과음 20종이 모두 실리고, 배경음악 4곡은 이음매 없이 반복되도록 루프가 켜져 있는지
func _test_audio_assets() -> void:
	var missing := PackedStringArray()
	for sfx_name in Audio.SFX_LEVELS:
		if not Audio._sfx.has(sfx_name):
			missing.append(String(sfx_name))
	_check(missing.is_empty(), "효과음 %d종 모두 실림" % Audio.SFX_LEVELS.size(), "빠짐: %s" % (", ".join(missing) if not missing.is_empty() else "없음"))
	var details := PackedStringArray()
	var ok := true
	for music_name in ["title", "ch1", "ch2", "ch3"]:
		var stream := load(Audio.MUSIC_DIR + music_name + ".wav") as AudioStreamWAV
		var looping := stream != null and stream.loop_mode == AudioStreamWAV.LOOP_FORWARD
		var length := stream.get_length() if stream else 0.0
		ok = ok and looping and length > 30.0
		details.append("%s %.0f초 루프=%s" % [music_name, length, looping])
	_check(ok, "배경음악 4곡: 30초 넘고 끝없이 반복", ", ".join(details))


## 게임 이벤트를 들으면 소리가 나는지 (저격 → 총소리, 장전 끝 → 딸깍, 장 시작 → 그 장의 음악)
func _test_audio_events() -> void:
	Audio._last_played.clear()
	GameEvents.shot_fired.emit(Vector2.ZERO, Vector2.RIGHT, false)
	var shot := false
	for voice in Audio._pool:
		if voice.playing and voice.stream == Audio._sfx[&"shoot"]:
			shot = true
	GameEvents.rifle_reloaded.emit()
	var reload := false
	for voice in Audio._pool:
		if voice.playing and voice.stream == Audio._sfx[&"reload"]:
			reload = true
	GameEvents.level_started.emit(1)
	await _ticks(2)
	var music_ok := Audio.current_music == &"ch2"
	GameEvents.level_started.emit(2)
	await _ticks(2)
	music_ok = music_ok and Audio.current_music == &"ch3"
	_check(shot and reload and music_ok, "소리: 저격 → 총소리, 장전 끝 → 딸깍 방울, 장 시작 → 그 장 음악",
			"총소리 %s, 장전 %s, 음악 %s" % [shot, reload, Audio.current_music])


## 저장: 장·체크포인트 기록, 열린 장은 줄지 않음, 끝까지 깨면 이어하기만 지움
func _test_save_roundtrip() -> void:
	SaveGame.clear()
	var empty := not SaveGame.has_save() and SaveGame.load_progress().is_empty()
	SaveGame.save_progress(1, Vector2(320, 448))
	var p := SaveGame.load_progress()
	var saved: bool = SaveGame.has_save() and int(p["chapter"]) == 1 and p["feet"] == Vector2(320, 448) and int(p["unlocked"]) == 1
	SaveGame.save_progress(0, Vector2(100, 200))
	var keeps_unlocked := SaveGame.unlocked_chapter() == 1 and int(SaveGame.load_progress()["chapter"]) == 0
	SaveGame.finish_game(2)
	var finished := not SaveGame.has_save() and SaveGame.unlocked_chapter() == 2
	SaveGame.clear()
	_check(empty and saved and keeps_unlocked and finished, "저장: 장·체크포인트 기록 → 다시 읽기, 열린 장 유지, 엔딩 후 이어하기만 지움",
			"처음 빈 상태 %s, 저장 %s, 열린 장 유지 %s, 엔딩 %s" % [empty, saved, keeps_unlocked, finished])


## 설정: 소리 크기가 버스에 바로 들어가고, 0 이면 음소거, 화면 흔들림 0 이면 카메라가 흔들리지 않음
func _test_settings_apply() -> void:
	var before := [Settings.master_volume, Settings.music_volume, Settings.sfx_volume, Settings.screen_shake]
	Settings.set_value(&"music_volume", 0.5)
	var music_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Music"))
	Settings.set_value(&"sfx_volume", 0.0)
	var sfx_muted := AudioServer.is_bus_mute(AudioServer.get_bus_index(&"SFX"))
	var file_ok := FileAccess.file_exists(Settings.path)
	var camera := GameCamera.new()
	add_child(camera)
	await _ticks(1)
	camera.trauma = 0.0
	Settings.set_value(&"screen_shake", 0.0)
	camera.add_trauma(0.8)
	var no_shake := is_zero_approx(camera.trauma)
	Settings.set_value(&"screen_shake", 1.0)
	camera.add_trauma(0.5)
	var shake := camera.trauma > 0.4
	remove_child(camera)
	camera.free()
	Settings.set_value(&"master_volume", before[0])
	Settings.set_value(&"music_volume", before[1])
	Settings.set_value(&"sfx_volume", before[2])
	Settings.set_value(&"screen_shake", before[3])
	_check(absf(music_db - linear_to_db(0.5)) < 0.01 and sfx_muted and file_ok and no_shake and shake,
			"설정: 음악 크기 → 버스 dB, 효과음 0 → 음소거, 파일 저장, 화면 흔들림 0 → 안 흔들림",
			"음악 %.1fdB, 효과음 음소거 %s, 저장 %s, 흔들림 끔 %s / 켬 %s" % [music_db, sfx_muted, file_ok, no_shake, shake])


## 이어하기: 저장된 장·체크포인트에서 메인 씬이 시작하고, 시작하자마자 그 자리를 다시 저장
func _test_continue_from_save() -> void:
	_teardown()
	SaveGame.clear()
	var probe := AsciiLevel.new()
	probe.map_file = LevelCatalog.get_level(1)["file"]
	add_child(probe)
	await _ticks(1)
	var feet := probe.player_spawn + Vector2(TILE * 3, 0)
	remove_child(probe)
	probe.free()
	SaveGame.pending = {"chapter": 1, "feet": feet}
	var main: Node = load("res://scenes/main/main.tscn").instantiate()
	main.set("story_enabled", false)
	add_child(main)
	await _ticks(1)
	var player: Player = main.get("player")
	var at_checkpoint := player.checkpoint_feet().distance_to(feet) < 1.0
	var progress := SaveGame.load_progress()
	var saved: bool = int(main.get("level_index")) == 1 and int(progress.get("chapter", -1)) == 1 and (progress.get("feet", Vector2.ZERO) as Vector2).distance_to(feet) < 1.0
	_check(at_checkpoint and saved and SaveGame.pending.is_empty(), "이어하기: 저장된 제2장 체크포인트에서 시작 + 바로 저장",
			"장 %d, 체크포인트 발 %s (목표 %s), 저장 %s" % [main.get("level_index"), player.checkpoint_feet(), feet, progress])
	remove_child(main)
	main.free()
	SaveGame.clear()


## 일시정지: 열면 게임이 멈추고 창이 보이며, 계속하기로 다시 움직인다
func _test_pause_menu() -> void:
	var main: Node = load("res://scenes/main/main.tscn").instantiate()
	main.set("return_to_title", false)
	main.set("story_enabled", false)
	add_child(main)
	await _ticks(3)
	var menu: PauseMenu = main.get("pause_menu")
	menu.open()
	var paused := get_tree().paused and menu.visible
	menu.resume()
	var resumed := not get_tree().paused and not menu.visible
	_check(paused and resumed, "일시정지: 열면 멈춤 + 창, 계속하기로 다시 움직임", "멈춤 %s, 다시 %s" % [paused, resumed])
	remove_child(main)
	main.free()
	SaveGame.clear()


## 타이틀: 저장이 없으면 이어하기·장 선택이 꺼져 있고, 저장이 있으면 그 장 이름으로 켜진다. 타이틀 음악이 흐른다.
func _test_title_screen() -> void:
	SaveGame.clear()
	var title: Control = load("res://scenes/menu/title.tscn").instantiate()
	add_child(title)
	await _ticks(2)
	var buttons: Dictionary = title.get("buttons")
	var fresh: bool = buttons[&"continue"].disabled and not buttons[&"new"].disabled and buttons[&"chapters"].disabled and Audio.current_music == &"title"
	remove_child(title)
	title.free()
	SaveGame.save_progress(1, Vector2(320, 448))
	title = load("res://scenes/menu/title.tscn").instantiate()
	add_child(title)
	await _ticks(2)
	buttons = title.get("buttons")
	var chapter3 := title.find_child("Chapter2", true, false) as Button
	var with_save: bool = not buttons[&"continue"].disabled and String(buttons[&"continue"].text).contains("제2장") and not buttons[&"chapters"].disabled and chapter3 != null and chapter3.disabled
	remove_child(title)
	title.free()
	SaveGame.clear()
	_check(fresh and with_save, "타이틀: 저장 없으면 이어하기·장 선택 꺼짐, 있으면 '이어하기 · 제2장' + 열린 장까지만 선택",
			"처음 %s, 저장 뒤 %s" % [fresh, with_save])


# ───────────────────────────── 이야기 ─────────────────────────────

const STORY_ACTIONS := [&"soul_enter", &"hand_in", &"hand_out", &"pat", &"souls_parade", &"hurry", &"big_moon", &"empty",
	&"ledger", &"ledger_off", &"souls_gather", &"crown", &"mochi", &"souls_rise",
	&"npc_ascend", &"npc_follow", &"pinwheel_fix", &"pinwheel_spin"]
const STORY_TRIGGERS := ["start", "area", "checkpoint", "npc", "exit", "whisper"]


## 키 한 번 톡 (누르고 떼기)
func _tap_key(key: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		ev.keycode = key
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await _ticks(1)


## 대화창이 닫힐 때까지 Space 로 넘긴다. 누른 횟수를 돌려준다.
func _advance_dialog(dialog: StoryDialog, max_presses: int = 60) -> int:
	var presses := 0
	while dialog.is_active() and presses < max_presses:
		await _tap_key(KEY_SPACE)
		presses += 1
	await _ticks(2)
	return presses


func _story_line_problems(line: Array, where: String) -> PackedStringArray:
	var problems := PackedStringArray()
	if line.size() < 2 or String(line[1]).strip_edges() == "":
		problems.append("%s: 빈 대사" % where)
		return problems
	var speaker := String(line[0])
	if speaker != "" and not StoryScript.SPEAKERS.has(speaker):
		problems.append("%s: 모르는 말하는 이 %s" % [where, speaker])
	if line.size() > 2 and not STORY_ACTIONS.has(StringName(line[2])):
		problems.append("%s: 모르는 연출 %s" % [where, line[2]])
	return problems


## 대본: 장면·이야기 지점의 형식, 말하는 이·연출 이름, 맵과의 연결(석등·떠도는 넋·인물 자리·나룻배)
func _test_story_script() -> void:
	var problems := PackedStringArray()
	var lines := 0
	for id in [&"prologue", &"incident", &"ending", &"epilogue"]:
		var scene := StoryScript.scene(id)
		if scene.is_empty():
			problems.append("장면 %s 없음" % id)
		for i in scene.size():
			problems.append_array(_story_line_problems(scene[i], "%s[%d]" % [id, i]))
			lines += 1
	var ids := {}
	var beats := 0
	for chapter in LevelCatalog.count():
		var probe := AsciiLevel.new()
		probe.map_file = LevelCatalog.get_level(chapter)["file"]
		add_child(probe)
		var npcs: Array = LevelCatalog.get_level(chapter).get("npcs", [])
		if probe.npc_spots.size() != npcs.size():
			problems.append("제%d장: 인물 자리 %d칸 / 인물 %d명" % [chapter + 1, probe.npc_spots.size(), npcs.size()])
		for k in range(1, probe.npc_spots.size()):
			if probe.npc_spots[k].x < probe.npc_spots[k - 1].x:
				problems.append("제%d장: 인물 자리가 왼쪽부터가 아님" % [chapter + 1])
		for beat: Dictionary in StoryScript.beats(chapter):
			beats += 1
			var id: String = beat["id"]
			if ids.has(id):
				problems.append("id 겹침 %s" % id)
			ids[id] = true
			if not STORY_TRIGGERS.has(beat["trigger"]):
				problems.append("%s: 모르는 trigger %s" % [id, beat["trigger"]])
			if beat.has("npc") and not npcs.has(beat["npc"]):
				problems.append("%s: 이 장에 없는 인물 %s" % [id, beat["npc"]])
			if beat["trigger"] == "checkpoint" and not _checkpoint_near(probe, int(beat["col"])):
				problems.append("%s: %d열 근처에 석등(C) 없음" % [id, beat["col"]])
			if beat["trigger"] == "whisper" and not _decor_near(probe, "Y", int(beat["col"])):
				problems.append("%s: %d열에 떠도는 넋(Y) 없음" % [id, beat["col"]])
			if beat.has("col") and int(beat["col"]) >= int(probe.bounds.size.x / TILE):
				problems.append("%s: 맵 밖 열 %d" % [id, beat["col"]])
			for i in (beat["lines"] as Array).size():
				problems.append_array(_story_line_problems(beat["lines"][i], "%s[%d]" % [id, i]))
				lines += 1
		if chapter == 1 and probe.decor_positions("B").is_empty():
			problems.append("제2장 나루터에 나룻배(B) 없음")
		remove_child(probe)
		probe.free()
	_check(problems.is_empty(), "이야기 대본: 장면 4개 + 장마다 이야기 지점, 말하는 이·연출·맵 연결이 모두 맞음",
		"대사 %d줄, 이야기 지점 %d개%s" % [lines, beats, "" if problems.is_empty() else " — " + ", ".join(problems)])


func _checkpoint_near(level: AsciiLevel, col: int) -> bool:
	for checkpoint in level.checkpoint_states():
		if absi(int((checkpoint["feet"] as Vector2).x / TILE) - col) <= 1:
			return true
	return false


func _decor_near(level: AsciiLevel, kind: String, col: int) -> bool:
	for feet in level.decor_positions(kind):
		if absf(feet.x - (col + 0.5) * TILE) < TILE:
			return true
	return false


## 대화창: 떠 있는 동안 게임이 멈추고, Space 로 한 줄씩 넘기면 끝에 다시 움직인다.
## Esc 는 남은 대사를 건너뛰되 연출 신호는 모두 보낸다 (인물·넋이 끝 상태에 닿도록).
func _test_story_dialog() -> void:
	var dialog := StoryDialog.new()
	add_child(dialog)
	var started := []
	dialog.line_started.connect(func(i: int, _line: Array) -> void: started.append(i))
	var lines := [["여우비", "하나 둘 셋 넷 다섯 여섯 일곱 여덟 아홉 열"], ["", "둘", &"pat"], ["넋", "셋"]]
	dialog.play(lines)
	await _ticks(2)
	var paused := get_tree().paused and dialog.is_active()
	var presses := await _advance_dialog(dialog)
	var resumed := not get_tree().paused and not dialog.is_active()
	var all_lines := started == [0, 1, 2]
	started.clear()
	dialog.play(lines)
	await _ticks(2)
	await _tap_key(KEY_ESCAPE)
	await _ticks(3)
	var skipped := not dialog.is_active() and not get_tree().paused and dialog.was_skipped() and started == [0, 1, 2]
	remove_child(dialog)
	dialog.free()
	get_tree().paused = false
	_check(paused and resumed and all_lines and skipped, "대화창: 뜨면 게임 멈춤 → Space 로 넘기면 다시 움직임, Esc 는 건너뛰되 연출 신호는 다 보냄",
		"멈춤 %s, %d번 눌러 끝 → 다시 움직임 %s, 세 줄 모두 %s, 건너뛰기 %s" % [paused, presses, resumed, all_lines, skipped])


## 풀린 넋 행렬: 처치한 만큼 따라오고, 석등에 불이 켜지면 모두 올라가며(올라간 수 알림), 쓰러지면 흩어진다 (이야기 속 넋은 남음)
func _test_soul_trail() -> void:
	await _setup(CHECK_MAP)
	var trail := SoulTrail.new()
	add_child(trail)
	trail.set(&"_player", _player)
	for i in 3:
		GameEvents.enemy_killed.emit(_player, _player.global_position + Vector2(80 + i * 20, -10))
	await _ticks(120)
	var following := trail.following_count()
	var near := true
	for soul: Dictionary in trail.get(&"_souls"):
		near = near and (soul["pos"] as Vector2).distance_to(_player.global_position) < 140.0
	var guided := [0]
	var on_guided := func(count: int, _p: Vector2) -> void: guided[0] += count
	GameEvents.souls_guided.connect(on_guided)
	Input.action_press(&"move_right")
	await _ticks(90)
	Input.action_release(&"move_right")
	GameEvents.souls_guided.disconnect(on_guided)
	await _ticks(int(SoulTrail.ASCEND_TIME * 120.0) + 60)
	var gone := (trail.get(&"_souls") as Array).is_empty()
	trail.add_soul(_player.global_position)
	trail.add_soul(_player.global_position, true)
	await _ticks(30)
	_player.die()
	for i in 240:
		await _ticks(1)
		if not _player.is_dead():
			break
	await _ticks(int(SoulTrail.SCATTER_TIME * 120.0) + 20)
	var kept := trail.following_count()
	remove_child(trail)
	trail.free()
	_check(following == 3 and near and guided[0] == 3 and gone and kept == 1,
		"풀린 넋 행렬: 처치 3 → 3명 따라옴 → 석등에서 3명 올라감 → 쓰러지면 흩어지고 이야기 속 넋 1명만 남음",
		"따라옴 %d (여우비 곁 %s), 올라감 %d, 다 사라짐 %s, 쓰러진 뒤 남음 %d" % [following, near, guided[0], gone, kept])


## 게임 속 이야기: 제1장 시작 대사(게임 멈춤) → 윗마당 석등에 불이 켜지면 할머니 넋 이야기 → 넋 불빛이 되어 올라감,
## 장 끝 문에서 대사 뒤 제2장 → 돌탑 강변 아이 넋에게 다가가면 바람개비를 고쳐 주고 아이가 따라온다. 본 이야기는 저장된다.
func _test_story_in_game() -> void:
	_teardown()
	SaveGame.clear()
	var main: Node = load("res://scenes/main/main.tscn").instantiate()
	main.set("return_to_title", false)
	main.set("story_enabled", true)  # 게임에서는 꺼 두었지만 켜면 제대로 도는지 검사
	add_child(main)
	var dialog: StoryDialog = main.get("dialog")
	var story: StoryDirector = main.get("story")
	var player: Player = main.get("player")
	var level: AsciiLevel = main.get("level")
	await _ticks(int(StoryDirector.START_DELAY * 120.0) + 30)
	var start_shown := dialog.is_active() and get_tree().paused
	await _advance_dialog(dialog)
	var start_seen := SaveGame.story_seen("ch1_start") and not get_tree().paused
	# 윗마당 석등(109열)에 불 → 할머니 넋
	var grandma: StoryNpc = (story.get("_npcs") as Dictionary).get(&"grandma")
	var grandma_at_spot := grandma != null and not level.npc_spots.is_empty() and grandma.position.distance_to(level.npc_spots[0]) < 1.0
	player.global_position = Vector2((109 + 0.5) * TILE, 19 * TILE) - Vector2(0, 15)
	player.velocity = Vector2.ZERO
	var opened := false
	for i in 240:
		await _ticks(1)
		if dialog.is_active():
			opened = true
			break
	await _advance_dialog(dialog)
	var grandma_done := grandma != null and grandma.is_gone() and SaveGame.story_seen("ch1_grandma")
	# 장 끝 문 → 대사 → 제2장
	GameEvents.level_exit_reached.emit()
	var exit_talk := false
	for i in 240:
		await _ticks(1)
		if dialog.is_active():
			exit_talk = true
			break
	await _advance_dialog(dialog)
	for i in 480:
		await _ticks(1)
		if int(main.get("level_index")) == 1:
			break
	var in_ch2 := int(main.get("level_index")) == 1
	await _ticks(int(StoryDirector.START_DELAY * 120.0) + 30)
	await _advance_dialog(dialog)
	# 돌탑 강변: 아이 넋에게 다가간다
	var child: StoryNpc = (story.get("_npcs") as Dictionary).get(&"child")
	var trail: SoulTrail = main.get("trail")
	var child_talk := false
	if child != null:
		player.global_position = child.global_position + Vector2(-50, -15)
		player.velocity = Vector2.ZERO
		for i in 240:
			await _ticks(1)
			if dialog.is_active():
				child_talk = true
				break
		await _advance_dialog(dialog)
	var child_done := child != null and child.pinwheel_spinning and child.is_gone() and trail.following_count() >= 1
	remove_child(main)
	main.free()
	get_tree().paused = false
	SaveGame.clear()
	_check(start_shown and start_seen and grandma_at_spot and opened and grandma_done and exit_talk and in_ch2 and child_talk and child_done,
		"게임 속 이야기: 장 시작 대사 → 석등에 불 켜면 할머니 넋 이야기·승천 → 장 끝 대사 → 제2장 아이 넋 바람개비·따라옴",
		"시작 대사 %s(저장 %s), 할머니 자리 %s, 석등 대화 %s, 할머니 떠남 %s, 장 끝 대사 %s, 제2장 %s, 아이 대화 %s, 아이 따라옴 %s" % [
			start_shown, start_seen, grandma_at_spot, opened, grandma_done, exit_talk, in_ch2, child_talk, child_done])


## 이야기 무대: 프롤로그를 끝까지 넘기면 큰 손이 내려와 쓰담쓰담(하트), 넋 불빛이 문으로 들어가고, 끝나면 finished
func _test_story_stage() -> void:
	SaveGame.pending = {"story": [&"prologue"]}
	var stage: StoryStage = load("res://scenes/story/story.tscn").instantiate()
	stage.leave_scene = false
	var done := [false]
	stage.finished.connect(func() -> void: done[0] = true)
	add_child(stage)
	var dialog: StoryDialog = stage.dialog
	var lowest_lift := 1.0
	var max_hearts := 0
	var max_souls := 0
	var presses := 0
	for i in 3600:
		await _ticks(1)
		var hand: Node2D = stage.get("_hand")
		lowest_lift = minf(lowest_lift, float(hand.get("lift")))
		var fx: Node2D = stage.get("_fx")
		max_hearts = maxi(max_hearts, (fx.get("_hearts") as Array).size())
		max_souls = maxi(max_souls, (fx.get("_souls") as Array).size())
		if done[0]:
			break
		if dialog.is_active() and i % 48 == 47:
			await _tap_key(KEY_SPACE)
			presses += 1
	remove_child(stage)
	stage.free()
	SaveGame.pending = {}
	_check(done[0] and lowest_lift < 0.1 and max_hearts > 0 and max_souls >= 4,
		"이야기 무대(프롤로그): 큰 손이 내려와 쓰담쓰담 → 하트, 넋 불빛들이 문으로, 끝까지 넘기면 끝남",
		"끝 %s (%d번 넘김), 손 가장 낮은 위치 %.2f, 하트 최대 %d개, 넋 최대 %d개" % [done[0], presses, lowest_lift, max_hearts, max_souls])
