extends Node
## 시각 검증용 자동 플레이 + 스크린샷 캡처 (렌더링이 필요하므로 --headless 없이 실행).
## 실행: godot --path . --fixed-fps 120 res://tests/capture.tscn -- --out=<저장 폴더>
## 메인 레벨에서: 조준 → 저격(예광탄) → 이동 → 적 예비 동작 → 1HP 사망 → 체크포인트 리스폰.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")

var _out_dir := "user://captures"
var _player: Player
var _level: AsciiLevel
var _log := PackedStringArray()


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	SaveGame.path = "user://shots_save.cfg"  # 실제 저장 파일은 건드리지 않는다
	var main := MAIN_SCENE.instantiate()
	main.set("story_enabled", false)
	add_child(main)
	_player = main.get_node("Player") as Player
	_level = main.get_node("Level") as AsciiLevel
	_player.rifle.use_aim_override = true
	GameEvents.player_died.connect(func(pos: Vector2) -> void:
		_log.append("  ↳ 사망 위치 (%.0f,%.0f) vel=(%.0f,%.0f)" % [pos.x, pos.y, _player.velocity.x, _player.velocity.y]))
	await _run()
	FileAccess.open(_out_dir.path_join("capture_log.txt"), FileAccess.WRITE).store_string("\n".join(_log))
	get_tree().quit()


func _run() -> void:
	var rifle := _player.rifle
	var first := _nearest_enemy()
	rifle.aim_override = first.global_position
	await _ticks(40)
	await _shot("01_aim")
	rifle.try_fire()
	await _ticks(3)
	await _shot("02_snipe_tracer")

	# 반동 점프: 장전이 끝나면 바로 아래를 쏴서 떠오른다
	await _until(func() -> bool: return rifle.can_fire(), 120)
	rifle.aim_override = _player.global_position + Vector2(0, 200)
	await _ticks(1)
	var y0 := _player.global_position.y
	rifle.try_fire()
	await _until(func() -> bool: return _player.velocity.y >= 0.0, 120)
	_log.append("  ↳ 반동 점프 최고 높이 %.1fpx" % (y0 - _player.global_position.y))
	await _shot("03_recoil_jump_apex")
	await _until(func() -> bool: return _player.is_on_floor(), 120)

	# 구덩이 A(x 736~864)를 점프로 넘어 돌계단 앞 길로
	_press(&"move_right")
	await _until(func() -> bool: return _player.global_position.x > 724.0, 300)
	_log.append("  ↳ 점프 시작 x=%.1f vx=%.0f floor=%s" % [_player.global_position.x, _player.velocity.x, _player.is_on_floor()])
	_player.queue_jump()
	_press(&"jump")  # 끝까지 눌러야 최대 높이/체공 (일찍 떼면 점프 컷으로 짧아져 구덩이에 빠짐)
	await _until(func() -> bool: return _player.state_machine.is_in(&"Fall"), 90)  # 정점 통과까지 유지
	_release(&"jump")
	await _until(func() -> bool: return _player.global_position.x > 880.0 and _player.is_on_floor(), 300)
	_release(&"move_right")

	# 저격 언덕 위 체크포인트(x 1328, 발 480)를 지나며 골짜기를 내려다본다
	_player.global_position = Vector2(1328.0, 465.0)
	_player.velocity = Vector2.ZERO
	await _ticks(20)
	rifle.aim_override = _level.enemies[1].global_position
	await _ticks(10)
	await _shot("03b_perch_checkpoint_view")
	# 골짜기 바닥(x 1968, 발 736)에 내려가 가만히 서서 적이 다가오게 한다 (일부러 쏘지 않음)
	_player.global_position = Vector2(1968.0, 721.0)
	_player.velocity = Vector2.ZERO
	await _ticks(2)
	# 람다는 지역 변수를 값으로 복사해 캡처하므로, 결과는 참조형(Dictionary)에 담는다
	var found := {}
	await _until(func() -> bool:
		for enemy in _level.enemies:
			if enemy.state == Enemy.EnemyState.WINDUP:
				found["enemy"] = enemy
				return true
		return false, 600)
	var attacker: Enemy = found.get("enemy")
	if attacker == null:
		_log.append("예비 동작에 들어간 적 없음")
		return
	_release(&"move_right")
	rifle.aim_override = _player.global_position + Vector2(200, -60)
	_log.append("  ↳ 예비 동작 시작: 적 x=%.1f dir=%d / 플레이어 x=%.1f vx=%.0f" % [
		attacker.global_position.x, attacker.attack_rect().get_center().x - attacker.global_position.x, _player.global_position.x, _player.velocity.x])
	await _ticks(10)
	await _shot("04_enemy_windup")
	await _until(func() -> bool: return _player.hp < _player.max_hp, 120)
	await _ticks(4)
	await _shot("05_hurt_knockback")
	# HP 를 1 로 낮추고 다시 맞게 해 사망 → 체크포인트 리스폰까지 확인
	await _until(func() -> bool: return not _player.is_invulnerable(), 240)
	_player.hp = 1
	await _until(func() -> bool: return _player.is_dead(), 600)
	await _ticks(4)
	await _shot("06_player_dead")
	await _until(func() -> bool: return not _player.is_dead(), 240)
	await _ticks(10)
	await _shot("07_respawn_checkpoint")


func _nearest_enemy() -> Enemy:
	var best: Enemy = null
	for enemy in _level.enemies:
		if best == null or enemy.global_position.distance_to(_player.global_position) < best.global_position.distance_to(_player.global_position):
			best = enemy
	return best


## 캡처 창이 포커스를 잃으면 Godot 이 눌린 입력을 모두 해제한다 → 누르고 있어야 할 입력을 매 틱 다시 적용
var _held: Dictionary = {}


func _press(action: StringName) -> void:
	_held[action] = true
	Input.action_press(action)


func _release(action: StringName) -> void:
	_held.erase(action)
	Input.action_release(action)


func _reapply_held() -> void:
	for action in _held:
		if not Input.is_action_pressed(action):
			Input.action_press(action)


func _ticks(n: int) -> void:
	for i in n:
		_reapply_held()
		await get_tree().physics_frame


func _until(condition: Callable, max_ticks: int) -> bool:
	for i in max_ticks:
		if condition.call():
			return true
		_reapply_held()
		await get_tree().physics_frame
	_log.append("조건 대기 시간 초과 (%d틱)" % max_ticks)
	return false


func _shot(label: String) -> void:
	# frame_post_draw 는 창이 최소화/가려지면 오지 않아 무한 대기가 된다 → 프레임 신호로 대신 기다림
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":  # 헤드리스에서는 로직/수치만 기록
		get_viewport().get_texture().get_image().save_png(_out_dir.path_join(label + ".png"))
	var cam := get_viewport().get_camera_2d() as GameCamera
	var alive := 0
	for enemy in _level.enemies:
		if not enemy.is_dead():
			alive += 1
	_log.append("%s: state=%s pos=(%.0f,%.0f) vel=(%.0f,%.0f) hp=%d/%d spawn=(%.0f,%.0f) deaths=%d enemies_alive=%d/%d rifle_cd=%.2f zoom=%.2f trauma=%.2f" % [
		label, _player.state_machine.current_name(), _player.global_position.x, _player.global_position.y,
		_player.velocity.x, _player.velocity.y, _player.hp, _player.max_hp, _player.spawn_position.x, _player.spawn_position.y,
		_player.deaths, alive, _level.enemies.size(), _player.rifle.cooldown_left,
		cam.zoom.x if cam else 0.0, cam.trauma if cam else 0.0])
