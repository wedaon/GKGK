extends Node2D
## 연출(FX) 감독: GameEvents 신호를 받아 이펙트를 만든다. 게임 규칙은 전혀 바꾸지 않는다.
## - 처치: 원형 충격파 + 붉은 파티클
## - 사격: 총구 화염·충격파 고리·연기 + 탄 궤적 + 탄피 + 탄착 섬광 (벽에 맞으면 불꽃·연기)
## - 반동 발사: 짧은 잔상 궤적 / 착지: 먼지
## - 한 발 다중 처치: 임팩트 프레임 (화면이 붉어지고 캐릭터가 검은 실루엣으로 잠깐 멈춤)
## 레이어: 레벨(z 0) < 임팩트 프레임 배경(z 5) < 캐릭터(z 10) < 조준선/예광탄(z 15)

@export var player_path: NodePath
@export var kill_color: Color = Color(1.0, 0.16, 0.2)
@export var afterimage_color: Color = Color(1.0, 0.35, 0.4)
@export var ring_radius: float = 150.0
@export var ring_time: float = 0.35
@export var afterimage_time: float = 0.28
@export var afterimage_interval: float = 0.035
@export var impact_frame_time: float = 0.09
@export var hard_landing_speed: float = 300.0
## 총구에서 약실(탄피가 튀어나오는 곳)까지의 거리
@export var casing_back_offset: float = 30.0

var _player: Player
var _trail_left: float = 0.0
var _trail_timer: float = 0.0
var _impact: ImpactBackdrop
var _fade_ramp: Gradient


## 확장하며 사라지는 원 (처치 충격파 / 총구 섬광 겸용)
class Ring:
	extends Node2D
	var radius: float = 150.0
	var duration: float = 0.35
	var width: float = 6.0
	var color: Color = Color.RED
	var filled: bool = false
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		if _t >= duration:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var k := _t / duration
		var grow := 1.0 - pow(1.0 - k, 3.0)  # ease-out: 빠르게 퍼졌다가 천천히
		if filled:
			draw_circle(Vector2.ZERO, radius * (1.0 - k * 0.5), Color(color, 1.0 - k))
		else:
			draw_arc(Vector2.ZERO, radius * grow, 0.0, TAU, 64, Color(color, 1.0 - k), lerpf(width, 1.0, k))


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


## 총구 화염: 사격 방향으로 길게 뻗는 별 모양 섬광 (rotation = 사격 방향)
class MuzzleFlash:
	extends Node2D
	var duration: float = 0.07
	var length: float = 38.0
	var _t: float = 0.0

	func _process(delta: float) -> void:
		_t += delta
		if _t >= duration:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var k := _t / duration
		_star(length * (1.0 - 0.35 * k), Color(1.0, 0.55, 0.15, 0.85 * (1.0 - k)))  # 바깥 주황
		_star(length * 0.6 * (1.0 - 0.5 * k), Color(1.0, 0.97, 0.8, 1.0 - k))  # 안쪽 흰 노랑

	## 앞으로 긴 가시 하나 + 비스듬한 짧은 가시 넷
	func _star(size: float, color: Color) -> void:
		var points := PackedVector2Array()
		var spikes := [[0.0, 1.0], [52.0, 0.42], [128.0, 0.2], [-128.0, 0.2], [-52.0, 0.42]]
		for i in spikes.size():
			var here := deg_to_rad(float(spikes[i][0]))
			var next := deg_to_rad(float(spikes[(i + 1) % spikes.size()][0]))
			if next < here:
				next += TAU
			points.append(Vector2.RIGHT.rotated(here) * size * float(spikes[i][1]))
			points.append(Vector2.RIGHT.rotated((here + next) * 0.5) * size * 0.1)  # 가시 사이 골
		draw_colored_polygon(points, color)


## 탄 궤적: 총구 쪽 끝이 탄착 지점으로 빨려 들어가며 가늘어지는 빛줄기
class ShotStreak:
	extends Node2D
	var from: Vector2
	var to: Vector2
	var duration: float = 0.16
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
		draw_line(tail, to, Color(1.0, 0.45, 0.35, 0.45 * (1.0 - k)), 7.0 * (1.0 - k) + 1.0)
		draw_line(tail, to, Color(1.0, 0.97, 0.85, 1.0 - k), 2.0)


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
	_fade_ramp = Gradient.new()
	_fade_ramp.set_color(0, Color(1, 1, 1, 1))
	_fade_ramp.set_color(1, Color(1, 1, 1, 0))
	_impact = ImpactBackdrop.new()
	_impact.z_index = 5
	_impact.visible = false
	add_child(_impact)
	GameEvents.enemy_killed.connect(_on_enemy_killed)
	GameEvents.shot_fired.connect(_on_shot_fired)
	GameEvents.recoil_launched.connect(_on_recoil_launched)
	GameEvents.player_landed.connect(_on_player_landed)
	GameEvents.multi_kill.connect(_on_multi_kill)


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
	_ring(pos, ring_radius, ring_time, 6.0, kill_color, false)
	_burst(pos, kill_color, 22, Vector2(120, 380), Vector2.UP, 150.0, 0.45)


func _on_shot_fired(origin: Vector2, hit_point: Vector2, hit_enemy: bool) -> void:
	var direction := (hit_point - origin).normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	# 총구: 화염 + 퍼지는 충격파 고리 + 위로 흩어지는 연기
	var flash := MuzzleFlash.new()
	flash.position = to_local(origin)
	flash.rotation = direction.angle()
	flash.z_index = 16  # 조준선(15) 위
	add_child(flash)
	_ring(origin, 9.0, 0.05, 1.0, Color(1.0, 0.97, 0.85), true)
	_ring(origin, 24.0, 0.14, 2.5, Color(1.0, 0.9, 0.7, 0.8), false)
	_smoke(origin + direction * 6.0, direction)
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
	# 탄착: 사거리 끝 허공에서 멈춘 탄은 아무것도 맞히지 않았으므로 효과 없음
	var in_air := is_instance_valid(_player) \
			and hit_point.distance_to(_player.rifle.shoulder_position()) > _player.rifle.max_range - 1.0
	if in_air:
		return
	_ring(hit_point, 8.0, 0.06, 1.0, Color(1.0, 0.97, 0.85), true)
	if not hit_enemy:
		_ring(hit_point, 16.0, 0.14, 2.0, Color(1.0, 0.85, 0.5, 0.8), false)
		_burst(hit_point, Color(1.0, 0.85, 0.5), 12, Vector2(80, 260), -direction, 70.0, 0.25)  # 벽에서 튀는 불꽃
		_smoke(hit_point - direction * 3.0, -direction)


func _on_recoil_launched(velocity: Vector2) -> void:
	_trail_left = afterimage_time
	_trail_timer = 0.0
	if is_instance_valid(_player):
		# 튕겨 나가는 반대쪽으로 먼지
		_burst(_player.global_position, Color(0.85, 0.85, 0.9), 8, Vector2(40, 140), -velocity.normalized(), 60.0, 0.35)


func _on_player_landed(impact_speed: float) -> void:
	if impact_speed < hard_landing_speed or not is_instance_valid(_player):
		return
	var feet := _player.global_position + Vector2(0, 15)
	_burst(feet, Color(0.8, 0.8, 0.85), 10, Vector2(30, 110), Vector2.UP, 160.0, 0.35)


func _on_multi_kill(_count: int, _pos: Vector2) -> void:
	HitStop.trigger(impact_frame_time, 0.02)
	_set_silhouettes(true)
	await get_tree().create_timer(impact_frame_time, true, false, true).timeout  # 배율 미적용 시간
	_set_silhouettes(false)


# ───────────────────────────── 도우미 ─────────────────────────────

func _ring(pos: Vector2, radius: float, duration: float, width: float, color: Color, filled: bool) -> void:
	var ring := Ring.new()
	ring.position = to_local(pos)
	ring.radius = radius
	ring.duration = duration
	ring.width = width
	ring.color = color
	ring.filled = filled
	ring.z_index = 12
	add_child(ring)


func _burst(pos: Vector2, color: Color, amount: int, speed: Vector2, direction: Vector2,
		spread_deg: float, lifetime: float) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = lifetime
	p.direction = direction if direction.length_squared() > 0.0 else Vector2.UP
	p.spread = spread_deg
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.gravity = Vector2(0, 700)
	p.damping_min = 80.0
	p.damping_max = 160.0
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	p.color = color
	p.color_ramp = _fade_ramp
	p.position = to_local(pos)
	p.z_index = 12
	add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


## 연기: direction 쪽으로 살짝 밀려 나갔다가 위로 떠오르며 흩어진다
func _smoke(pos: Vector2, direction: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 6
	p.lifetime = 0.5
	p.direction = direction
	p.spread = 35.0
	p.initial_velocity_min = 15.0
	p.initial_velocity_max = 70.0
	p.gravity = Vector2(0, -70)
	p.damping_min = 60.0
	p.damping_max = 120.0
	p.scale_amount_min = 3.0
	p.scale_amount_max = 6.0
	p.color = Color(0.82, 0.82, 0.88, 0.45)
	p.color_ramp = _fade_ramp
	p.position = to_local(pos)
	p.z_index = 12
	add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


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
	var tint := Color.BLACK if on else Color.WHITE
	if is_instance_valid(_player):
		_player.modulate = tint
	for enemy in get_tree().get_nodes_in_group(&"enemies"):
		(enemy as CanvasItem).modulate = tint
