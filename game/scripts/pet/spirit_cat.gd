class_name SpiritCat
extends CharacterBody2D
## 영혼 고양이 펫: 반투명하게 빛나는 작은 고양이 영혼이 플레이어를 따라다닌다.
## - 땅에서는 플레이어 뒤를 걷고 뛴다. 쉬면 앉았다가 잠들고, 적이 가까우면 하악질한다.
## - 플레이어가 공중에 뜨거나 길이 막히면(턱·구덩이·높은 곳) 땅을 떠나 플레이어 곁을 둥실 떠서 따라오고,
##   플레이어가 내려서면 그 뒤 바닥으로 사뿐히 내려앉는다.
## - 게임 규칙에는 끼어들지 않는다: 충돌 레이어가 없고, 떠 있는 동안은 벽도 통과한다.
## - 너무 멀어지면 푸른 불꽃과 함께 플레이어 곁으로 돌아온다.

const ANIMATIONS := {
	&"idle": {"fps": 6.0, "loop": true},
	&"walk": {"fps": 10.0, "loop": true},
	&"run": {"fps": 12.0, "loop": true},
	&"air": {"fps": 1.0, "loop": false},
	&"sit": {"fps": 5.0, "loop": true},
	&"sleep": {"fps": 1.5, "loop": true},
	&"hiss": {"fps": 6.0, "loop": true},
}
const SPIRIT_BLUE := Color(0.45, 0.75, 1.0)
## 영혼 몸빛: 푸르스름하고 살짝 비친다
const SPIRIT_TINT := Color(0.7, 0.9, 1.0, 0.8)

@export var player_path: NodePath
## 플레이어 뒤로 이만큼 떨어진 곳에 머문다
@export var follow_distance: float = 30.0
@export var walk_speed: float = 150.0
@export var run_speed: float = 340.0
## 목표와 이보다 멀면 뛴다
@export var run_distance: float = 90.0
@export var acceleration: float = 1400.0
@export var gravity: float = 1500.0
## 떠서 따라올 때: 플레이어 뒤·위 어디에 머무는지, 얼마나 빨리 따라붙는지, 위아래로 일렁이는 폭
@export var hover_offset: Vector2 = Vector2(-26.0, -20.0)
@export var hover_follow: float = 6.0
@export var hover_max_speed: float = 900.0
@export var hover_bob: float = 3.0
## 플레이어가 이만큼 공중에 있으면 떠오른다 (작은 턱 넘기 같은 짧은 점프에는 따라 뜨지 않는다)
@export var lift_after: float = 0.12
## 플레이어가 이만큼 땅에 서 있으면 내려앉는다
@export var land_after: float = 0.2
## 이보다 멀어지면 플레이어 곁으로 순간이동
@export var teleport_distance: float = 420.0
## 쉬기 시작해서 앉기 / 잠들기까지 (초)
@export var sit_after: float = 2.0
@export var sleep_after: float = 7.0
## 이 거리 안에 살아 있는 적이 있으면 하악질
@export var hiss_range: float = 150.0

var player: Player
var visual: CharacterVisual
var facing: int = 1
var rest_time: float = 0.0
var hissing: bool = false
## 지금 자세 (idle/run/sit/sleep/hiss/air) — 그림이 없어도 자세는 정해진다 (테스트·대체 도형용)
var pose: StringName = &"idle"
## 땅을 떠나 떠다니는 중인지
var floating: bool = false

var _glow: Node2D
var _wisps: CPUParticles2D
var _placed := false
var _pulse := 0.0
var _player_air_time := 0.0
var _player_ground_time := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	z_index = 9  # 플레이어(10) 뒤
	floor_snap_length = 4.0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(12, 8)
	shape.shape = rect
	add_child(shape)
	_glow = SpiritGlow.new()
	add_child(_glow)
	visual = CharacterVisual.new()
	visual.sprite_folder = "res://assets/sprites/pet"
	visual.frame_size = 64
	visual.scale = Vector2(0.38, 0.38)
	visual.sprite_offset = Vector2(0, -5.5)  # 칸의 47번째 줄(발) → 충돌체 바닥(+4): (−5.5 + 16) × 0.38 ≈ 4
	visual.smooth_filter = true
	visual.modulate = SPIRIT_TINT
	add_child(visual)
	visual.setup(ANIMATIONS)
	_wisps = _make_wisps()
	add_child(_wisps)
	player = get_node_or_null(player_path) as Player
	if player != null:
		player.respawned.connect(func() -> void: teleport_to_player(false))


func _physics_process(delta: float) -> void:
	if player == null:
		return
	if not _placed:
		# 메인 씬이 플레이어를 시작점에 놓은 뒤 첫 틱에 곁으로 온다
		_placed = true
		teleport_to_player(false)
		return
	if global_position.distance_to(player.global_position) > teleport_distance \
			or global_position.y > player.global_position.y + 360.0:
		teleport_to_player(true)
		return
	var on_ground := player.is_on_floor() and not player.is_dead()
	_player_air_time = 0.0 if on_ground else _player_air_time + delta
	_player_ground_time = _player_ground_time + delta if on_ground else 0.0
	var enemy := _nearest_enemy()
	if floating:
		_float(delta)
	else:
		_walk(delta, enemy)
	# 바라보는 쪽: 하악질이면 적, 움직이면 가는 쪽, 멈췄으면 플레이어
	if hissing:
		facing = 1 if enemy.global_position.x > global_position.x else -1
	elif absf(velocity.x) > 10.0:
		facing = 1 if velocity.x > 0.0 else -1
	elif absf(player.global_position.x - global_position.x) > 4.0:
		facing = 1 if player.global_position.x > global_position.x else -1
	_update_visual(delta)


func _walk(delta: float, enemy: Node2D) -> void:
	var dx := _follow_x() - global_position.x
	_update_rest(delta, dx)
	hissing = enemy != null and is_on_floor() and absf(dx) < run_distance and not player.is_dead()
	# 가로: 멀면 뛰고 가까우면 걷고, 다 왔으면 선다. 하악질하는 동안은 제자리
	var want := 0.0
	if absf(dx) > 6.0 and not hissing:
		want = signf(dx) * (run_speed if absf(dx) > run_distance else walk_speed)
	velocity.x = move_toward(velocity.x, want, acceleration * delta)
	# 떠오르기: 플레이어가 잠시 이상 공중에 있거나, 걸어서는 못 가는 길(벽·구덩이·높은 곳)일 때
	var blocked := false
	if is_on_floor() and want != 0.0:
		var wall := is_on_wall() and signf(get_wall_normal().x) == -signf(want)
		var gap := not _ground_at(global_position.x + signf(want) * 12.0)
		var high := player.global_position.y < global_position.y - 40.0
		blocked = wall or gap or high
	if _player_air_time > lift_after or blocked or (not is_on_floor() and velocity.y > 200.0):
		_lift()
		return
	if not is_on_floor():
		velocity.y = minf(velocity.y + gravity * delta, 900.0)
	move_and_slide()


func _lift() -> void:
	floating = true
	hissing = false
	rest_time = 0.0
	collision_mask = 0  # 떠 있는 동안은 벽을 지나간다 (영혼이니까)
	velocity.y = minf(velocity.y, -80.0)


func _float(delta: float) -> void:
	var landing := _player_ground_time > land_after
	var target: Vector2
	if landing:
		target = Vector2(_follow_x(), player.global_position.y + 11.0)  # 플레이어 뒤 바닥 (발 높이)
	else:
		var side := Vector2(hover_offset.x * float(player.facing), hover_offset.y)
		target = player.global_position + side + Vector2(0.0, sin(_pulse * 1.6) * hover_bob)
	var to := target - global_position
	velocity = (to * hover_follow).limit_length(hover_max_speed)
	global_position += velocity * delta
	if landing and to.length() < 3.0:
		# 내려앉기: 바닥에 붙이고 다시 걷는다
		global_position = target
		velocity = Vector2.ZERO
		collision_mask = 1
		floating = false
		apply_floor_snap()


## 플레이어 바로 뒤 바닥으로 옮긴다. effect 면 사라진 자리와 나타난 자리에 푸른 불꽃
func teleport_to_player(effect: bool) -> void:
	if effect:
		_puff(global_position)
	global_position = Vector2(_follow_x(), player.global_position.y + 11.0)  # 발 높이를 플레이어와 맞춘다
	velocity = Vector2.ZERO
	rest_time = 0.0
	floating = false
	collision_mask = 1
	apply_floor_snap()
	if effect:
		_puff(global_position)


## 머물 자리: 보통은 플레이어 뒤. 뒤가 벽 속이거나 바닥이 없으면 앞, 둘 다 안 되면 플레이어 발밑
func _follow_x() -> float:
	var feet_y := player.global_position.y + 10.0
	for side: float in [-float(player.facing), float(player.facing)]:
		var x := player.global_position.x + side * follow_distance
		if _standable(Vector2(x, feet_y)):
			return x
	return player.global_position.x


func _standable(point: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = 1
	return get_world_2d().direct_space_state.intersect_point(query, 1).is_empty() and _ground_below(point)


func _update_rest(delta: float, dx: float) -> void:
	var settled := absf(dx) < 10.0 and is_on_floor() and absf(player.velocity.x) < 5.0 and player.is_on_floor()
	rest_time = rest_time + delta if settled else 0.0


func _update_visual(delta: float) -> void:
	visual.set_facing(facing)
	var anim := &"idle"
	if floating:
		# 떠다닐 때: 빨리 날면 달리는 자세, 천천히 맴돌면 서 있는 자세
		anim = &"run" if velocity.length() > 160.0 else &"idle"
	elif not is_on_floor():
		anim = &"air"
	elif hissing:
		anim = &"hiss"
	elif absf(velocity.x) > 200.0:
		anim = &"run"
	elif absf(velocity.x) > 10.0:
		anim = &"walk"
	elif rest_time > sleep_after:
		anim = &"sleep"
	elif rest_time > sit_after:
		anim = &"sit"
	pose = anim
	visual.play(anim)
	# 숨 쉬듯 밝아졌다 어두워지는 빛과 일렁이는 투명도. 떠 있으면 더 밝게, 잠들면 은은하게
	_pulse += delta * 2.2
	var strength := 0.55 if anim == &"sleep" else (1.3 if floating else 1.0)
	_glow.modulate.a = strength * (0.75 + 0.25 * sin(_pulse))
	visual.modulate = Color(SPIRIT_TINT, SPIRIT_TINT.a + 0.08 * sin(_pulse * 1.3))
	_wisps.emitting = anim != &"sleep"
	_wisps.speed_scale = 1.6 if floating else 1.0  # 떠 있으면 도깨비불이 더 빨리 피어오른다


func _nearest_enemy() -> Node2D:
	var best: Node2D = null
	var best_d := hiss_range
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead():
			continue
		var d := enemy.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = enemy
	return best


func _ground_at(x: float) -> bool:
	return _ground_below(Vector2(x, global_position.y))


func _ground_below(from: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, 40.0), 1)
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## 몸에서 피어올라 지나간 자리에 남는 도깨비불
func _make_wisps() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 12
	p.lifetime = 1.0
	p.local_coords = false
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 5.0
	p.position = Vector2(0, -2)
	p.direction = Vector2.UP
	p.spread = 40.0
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 12.0
	p.gravity = Vector2(0, -16)
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(SPIRIT_BLUE, 0.8))
	ramp.set_color(1, Color(SPIRIT_BLUE, 0.0))
	p.color_ramp = ramp
	var glow := CanvasItemMaterial.new()
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = glow
	return p


## 순간이동할 때 터지는 푸른 불꽃
func _puff(at: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 14
	p.lifetime = 0.5
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 90.0
	p.gravity = Vector2(0, -60)
	p.damping_min = 60.0
	p.damping_max = 120.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(SPIRIT_BLUE, 1.0))
	ramp.set_color(1, Color(SPIRIT_BLUE, 0.0))
	p.color_ramp = ramp
	var glow := CanvasItemMaterial.new()
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = glow
	p.top_level = true
	p.global_position = at + Vector2(0, -4)
	p.z_index = 12
	get_parent().add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


## 고양이를 감싸는 푸른 빛 (더하기 섞기라 어두운 배경에서 빛나 보인다)
class SpiritGlow:
	extends Node2D

	func _ready() -> void:
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = add
		position = Vector2(0, -2)

	func _draw() -> void:
		# 바깥에서 안쪽으로 겹쳐 그려 가운데가 가장 밝은 타원
		for i in 6:
			var t := float(i) / 5.0
			var radius := lerpf(11.0, 3.0, t)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.75))
			draw_circle(Vector2.ZERO, radius, Color(SPIRIT_BLUE, 0.06 + 0.06 * t))
		draw_set_transform(Vector2.ZERO)
