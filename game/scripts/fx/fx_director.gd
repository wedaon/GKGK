extends Node2D
## 연출(FX) 감독: GameEvents 신호를 받아 이펙트를 만든다. 게임 규칙은 전혀 바꾸지 않는다.
## 섬광·연기·먼지는 Kenney CC0 그림을 게임 픽셀 크기로 줄인 것(assets/vfx/, SpriteFx — CREDITS.md), 탄 궤적·탄피·잔상은 코드로 그린다.
## - 처치: 맞은 자리가 번쩍 + 탄 방향으로 퍼지는 연기 + 화면 충격(ScreenFx). 적은 원래 쓰러지는 그림으로 사라진다 (피·핏자국은 넣지 않는다)
## - 사격: 총구 섬광·연기 + 탄 궤적 + 탄피, 벽·바닥에 맞으면 작은 섬광 + 먼지
## - 반동 발사: 짧은 잔상 궤적 + 먼지 / 강한 착지: 먼지
## - 한 발 다중 처치: 임팩트 프레임 (화면이 붉어지고 캐릭터가 검은 실루엣으로 멈춤) + 강한 화면 충격
## 레이어: 레벨(z 0) < 임팩트 프레임 배경(z 5) < 캐릭터(z 10) < 조준선/예광탄(z 15)

@export var player_path: NodePath
@export var afterimage_color: Color = Color(1.0, 0.3, 0.36)
@export var afterimage_time: float = 0.28
@export var afterimage_interval: float = 0.035
@export var impact_frame_time: float = 0.14
@export var hard_landing_speed: float = 300.0
## 총구에서 약실(탄피가 튀어나오는 곳)까지의 거리
@export var casing_back_offset: float = 30.0

## 임팩트 프레임: 붉은 배경 위 실루엣 색
const SILHOUETTE := Color.BLACK

var _player: Player
var _trail_left: float = 0.0
var _trail_timer: float = 0.0
var _impact: ImpactBackdrop


## 반동 잔상 하나 (스프라이트가 있으면 현재 프레임, 없으면 몸통 사각형)
class Ghost:
	extends Node2D
	var texture: Texture2D
	var tex_offset: Vector2 = Vector2.ZERO
	## 상체 층 (있을 때만): upper_pivot 을 축으로 upper_rotation 만큼 돌려 그린다
	var upper_texture: Texture2D
	var upper_pivot: Vector2 = Vector2.ZERO
	var upper_rotation: float = 0.0
	## 총 층 (따로 그리는 동작일 때만): 상체와 함께 돈 뒤 gun_pivot 을 축으로 gun_rotation 만큼 더 돈다
	var gun_texture: Texture2D
	var gun_pivot: Vector2 = Vector2.ZERO
	var gun_rotation: float = 0.0
	var body_size: Vector2 = Vector2(22, 30)
	var color: Color = Color.RED
	var life: float = 0.2
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		if _t >= life:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var tint := Color(color, (1.0 - _t / life) * 0.55)
		if texture != null:
			draw_texture(texture, tex_offset - texture.get_size() * 0.5, tint)
			if upper_texture != null:
				draw_set_transform(upper_pivot, upper_rotation)
				draw_texture(upper_texture, tex_offset - upper_pivot - upper_texture.get_size() * 0.5, tint)
				if gun_texture != null:
					draw_set_transform_matrix(Transform2D(upper_rotation, upper_pivot) * Transform2D(gun_rotation, gun_pivot - upper_pivot))
					draw_texture(gun_texture, tex_offset - gun_pivot - gun_texture.get_size() * 0.5, tint)
				draw_set_transform(Vector2.ZERO)
		else:
			draw_rect(Rect2(-body_size * 0.5, body_size), tint)


## 탄 궤적: 총구 쪽 끝이 탄착 지점으로 빨려 들어가며 가늘어지는 빛줄기
class ShotStreak:
	extends Node2D
	var from: Vector2
	var to: Vector2
	var duration: float = 0.12
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		if _t >= duration:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var k := _t / duration
		var tail := from.lerp(to, 1.0 - pow(1.0 - k, 2.0))
		draw_line(tail, to, Color(1.0, 0.15, 0.2, 0.35 * (1.0 - k)), 5.0, true)
		draw_line(tail, to, Color(1.0, 0.98, 0.92, 1.0 - k * 0.8), 1.6, true)


## 탄피: 뒤쪽 위로 튀어 올라 돌면서 떨어지고, 바닥(floor_y)에 한 번 튄 뒤 사라진다
class Casing:
	extends Node2D
	var velocity: Vector2
	var spin: float = 14.0
	var floor_y: float = INF
	var life: float = 0.6
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		if _t >= life:
			queue_free()
			return
		velocity.y += 900.0 * delta
		position += velocity * delta
		rotation += spin * delta
		if position.y >= floor_y and velocity.y > 0.0:
			position.y = floor_y
			velocity = Vector2(velocity.x * 0.5, -velocity.y * 0.35)
			spin *= 0.5
		queue_redraw()

	func _draw() -> void:
		var alpha := clampf((life - _t) / 0.2, 0.0, 1.0)
		draw_rect(Rect2(-2.5, -1.0, 5.0, 2.0), Color(0.9, 0.68, 0.25, alpha))
		draw_rect(Rect2(-2.5, -1.0, 1.5, 2.0), Color(0.55, 0.38, 0.12, alpha))


## 임팩트 프레임 배경: 카메라 화면 전체를 붉게 덮는다 (캐릭터보다 아래 z)
class ImpactBackdrop:
	extends Node2D
	var color: Color = Color(0.82, 0.04, 0.08, 0.95)

	func _draw() -> void:
		var cam := get_viewport().get_camera_2d()
		if cam == null:
			return
		var half := get_viewport_rect().size / cam.zoom  # 흔들림/줌 여유를 두고 화면의 2배 크기
		draw_rect(Rect2(cam.get_screen_center_position() - half, half * 2.0), color)


func _ready() -> void:
	_player = get_node_or_null(player_path) as Player
	_impact = ImpactBackdrop.new()
	_impact.z_index = 5
	_impact.visible = false
	add_child(_impact)
	GameEvents.enemy_killed.connect(_on_enemy_killed)
	GameEvents.shot_fired.connect(_on_shot_fired)
	GameEvents.recoil_launched.connect(_on_recoil_launched)
	GameEvents.player_landed.connect(_on_player_landed)
	GameEvents.multi_kill.connect(_on_multi_kill)
	GameEvents.player_damaged.connect(func(_a: int, _hp: int, at: Vector2) -> void: _screen_pulse(0.4, 0.0, 0.22, Color(0.9, 0.05, 0.1), 0.3, at))


func _process(delta: float) -> void:
	if _trail_left <= 0.0 or not is_instance_valid(_player):
		return
	_trail_left -= delta
	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = afterimage_interval
		_spawn_ghost()


# ───────────────────────────── 이벤트 → 이펙트 ─────────────────────────────

func _on_enemy_killed(_enemy: Node2D, pos: Vector2) -> void:
	var dir := _shot_direction()
	# 맞은 자리가 번쩍 (히트스톱 동안 가장 밝은 모습으로 멈춤 — 적을 다 덮지 않게 작게) → 탄이 날아간 쪽으로 연기
	SpriteFx.puff(self, "flash_px_%d.png" % (randi() % 3), pos, 0.12, 1.7, 2.0, Color(1.0, 0.88, 0.72, 1.0), Vector2.ZERO, true).z_index = 13
	for i in 2:
		var spread := dir.rotated(randf_range(-0.5, 0.5))
		SpriteFx.puff(self, "puff_white_px_%d.png" % (randi() % 3), pos + spread * 6.0, 0.45, 1.0, 1.8, Color(0.9, 0.88, 0.95, 0.5), spread * randf_range(50.0, 90.0)).z_index = 12
	_screen_pulse(0.35, 0.0, 0.05, Color.WHITE, 0.25, pos)


func _on_shot_fired(origin: Vector2, hit_point: Vector2, hit_enemy: bool) -> void:
	var direction := (hit_point - origin).normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	# 총구: 섬광(더하기 섞기로 번쩍) + 앞으로 밀려 나가는 흰 연기
	var flash := SpriteFx.puff(self, "flash_px_%d.png" % (randi() % 3), origin + direction * 6.0, 0.07, 1.6, 1.9, Color(1.0, 0.85, 0.6, 1.0), Vector2.ZERO, true)
	flash.z_index = 16  # 조준선(15) 위
	SpriteFx.puff(self, "puff_white_px_%d.png" % (randi() % 3), origin + direction * 10.0, 0.45, 0.9, 1.6, Color(1, 1, 1, 0.45), direction * 90.0 + Vector2(0, -20)).z_index = 14
	_screen_pulse(0.12, 0.0, 0.0, Color.WHITE, 0.1, origin)
	# 탄 궤적
	var streak := ShotStreak.new()
	streak.from = to_local(origin)
	streak.to = to_local(hit_point)
	streak.z_index = 16
	add_child(streak)
	# 탄피: 총구에서 총열 길이만큼 뒤(약실)에서 몸 뒤쪽 위로 튄다
	var casing := Casing.new()
	casing.position = to_local(origin - direction * casing_back_offset + Vector2(0.0, -3.0))
	casing.velocity = Vector2(-signf(direction.x) * randf_range(50.0, 110.0), -randf_range(170.0, 240.0))
	casing.spin = randf_range(10.0, 20.0) * -signf(direction.x)
	casing.z_index = 11
	if is_instance_valid(_player) and _player.is_on_floor():
		casing.floor_y = to_local(_player.global_position).y + 14.0
	add_child(casing)
	# 탄착: 사거리 끝 허공에서 멈춘 탄은 아무것도 맞히지 않았으므로 효과 없음. 적에 맞은 건 처치 연출이 맡는다
	var in_air := is_instance_valid(_player) \
			and hit_point.distance_to(_player.rifle.shoulder_position()) > _player.rifle.max_range - 1.0
	if in_air or hit_enemy:
		return
	SpriteFx.puff(self, "flash_px_%d.png" % (randi() % 3), hit_point - direction * 3.0, 0.08, 1.1, 1.3, Color(1.0, 0.85, 0.6, 1.0), Vector2.ZERO, true).z_index = 13
	SpriteFx.puff(self, "puff_white_px_%d.png" % (randi() % 3), hit_point - direction * 6.0, 0.5, 0.7, 1.4, Color(0.85, 0.82, 0.9, 0.5), -direction * 50.0).z_index = 12


func _on_recoil_launched(velocity: Vector2) -> void:
	_trail_left = afterimage_time
	_trail_timer = 0.0
	if is_instance_valid(_player):
		# 튕겨 나가는 반대쪽으로 먼지
		SpriteFx.puff(self, "puff_white_px_%d.png" % (randi() % 3), _player.global_position, 0.4, 0.8, 1.5, Color(0.85, 0.85, 0.9, 0.4), -velocity.normalized() * 70.0).z_index = 9


func _on_player_landed(impact_speed: float) -> void:
	if impact_speed < hard_landing_speed or not is_instance_valid(_player):
		return
	var feet := _player.global_position + Vector2(0, 15)
	for side in [-1.0, 1.0]:
		SpriteFx.puff(self, "puff_white_px_%d.png" % (randi() % 3), feet + Vector2(side * 6.0, -2.0), 0.4, 0.7, 1.3, Color(0.8, 0.8, 0.86, 0.4), Vector2(side * 60.0, -12.0)).z_index = 9


func _on_multi_kill(_count: int, pos: Vector2) -> void:
	HitStop.trigger(impact_frame_time, 0.0)
	_screen_pulse(0.7, 0.35, 0.18, Color(1.0, 0.95, 0.9), 0.4, pos)
	_set_silhouettes(true)
	await get_tree().create_timer(impact_frame_time, true, false, true).timeout  # 배율 미적용 시간
	_set_silhouettes(false)


# ───────────────────────────── 도우미 ─────────────────────────────

## 화면 후처리 충격 (메인 씬의 ScreenFx, 없으면 아무것도 안 함)
func _screen_pulse(aberration: float, blur: float, flash: float, color: Color, time: float, world: Vector2) -> void:
	var screen := get_tree().get_first_node_in_group(&"screen_fx") as ScreenFx
	if screen != null:
		screen.pulse(aberration, blur, flash, color, time, world)


## 방금 쏜 탄의 방향 (처치 연출이 그쪽으로 튄다)
func _shot_direction() -> Vector2:
	if is_instance_valid(_player):
		return _player.rifle.aim_direction
	return Vector2.RIGHT


func _spawn_ghost() -> void:
	var ghost := Ghost.new()
	ghost.position = to_local(_player.global_position)
	ghost.color = afterimage_color
	ghost.z_index = 9
	var visual := _player.visual
	if visual.has_sprites:
		var sprite := visual.sprite
		ghost.texture = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		ghost.tex_offset = sprite.position
		ghost.texture_filter = sprite.texture_filter
		ghost.scale = visual.scale  # 고해상도 그림을 줄여 쓰면 잔상도 같은 비율로
		if visual.facing < 0:
			ghost.scale.x = -ghost.scale.x
		if visual.has_upper:
			var upper := visual.upper_sprite
			ghost.upper_texture = upper.sprite_frames.get_frame_texture(upper.animation, upper.frame)
			ghost.upper_pivot = sprite.position + visual.upper_pivot
			ghost.upper_rotation = visual.get_upper_tilt()
			if visual.is_gun_separate():
				var gun := visual.gun_sprite
				ghost.gun_texture = gun.sprite_frames.get_frame_texture(gun.animation, gun.frame)
				ghost.gun_pivot = sprite.position + visual.gun_pivot
				ghost.gun_rotation = visual.get_gun_tilt()
	add_child(ghost)


## 임팩트 프레임: 붉은 배경을 켜고 캐릭터를 검은 실루엣으로 만든다 (부모 modulate 는 자식에 곱해진다)
func _set_silhouettes(on: bool) -> void:
	_impact.visible = on
	_impact.queue_redraw()
	var tint := SILHOUETTE if on else Color.WHITE
	if is_instance_valid(_player):
		_player.modulate = tint
	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		(enemy as CanvasItem).modulate = tint
