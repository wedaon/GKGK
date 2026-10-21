extends Label
## 디버그 HUD: 상태 기계, 이동 타이머, 저격총 장전/사격 수, 처치/사망 수, 카메라 값을 표시.
## F1(toggle_debug)로 켜고 끈다.

@export var player_path: NodePath
@export var camera_path: NodePath

var _player: Player
var _camera: GameCamera
var _kills: int = 0


func _ready() -> void:
	_player = get_node_or_null(player_path) as Player
	_camera = get_node_or_null(camera_path) as GameCamera
	add_theme_font_size_override(&"font_size", 13)
	add_theme_color_override(&"font_color", Color(0.82, 0.95, 0.92))
	add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.85))
	add_theme_constant_override(&"shadow_offset_x", 1)
	add_theme_constant_override(&"shadow_offset_y", 1)
	position = Vector2(12, 10)
	GameEvents.enemy_killed.connect(func(_e: Node2D, _p: Vector2) -> void: _kills += 1)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug"):
		visible = not visible


func _process(_delta: float) -> void:
	if not visible or not is_instance_valid(_player):
		return
	var sm := _player.state_machine
	var rifle := _player.rifle
	var v := _player.velocity
	var lines := PackedStringArray([
		"FPS %d   STATE %s (%.2fs)  ← %s" % [Engine.get_frames_per_second(), sm.current_name(), sm.time_in_state, sm.previous_name],
		"POS (%.0f, %.0f)   VEL (%.0f, %.0f)  |v| %.0f" % [_player.global_position.x, _player.global_position.y, v.x, v.y, v.length()],
		"FLOOR %s   COYOTE %.3f   JUMP BUFFER %.3f" % [_player.is_on_floor(), _player.coyote_timer, _player.jump_buffer_timer],
		"HP %d/%d%s" % [_player.hp, _player.max_hp,
			"  (무적 %.2f)" % _player.invulnerable_timer if _player.is_invulnerable() else ""],
		"RIFLE %s   aim %s   shots %d   kills %d   deaths %d" % [
			"READY" if rifle.cooldown_left <= 0.0 else "BOLT %.2f" % rifle.cooldown_left,
			rifle.sight_kind, rifle.shots_fired, _kills, _player.deaths],
	])
	if is_instance_valid(_camera):
		lines.append("CAM zoom %.2f  trauma %.2f" % [_camera.zoom.x, _camera.trauma])
	lines.append("A/D 이동 · Space 점프 · 좌클릭/J 저격 · R 리스폰 · F1 HUD")
	text = "\n".join(lines)
