class_name GameCamera
extends Camera2D
## 산나비식 속도감 카메라.
## - 추적: 프레임레이트 독립 지수 보간 (lerp 계수 = 1 - e^(-k·dt))
## - Lead Ahead: 속도 × lead_time 만큼 진행 방향을 미리 보여 주고, 조준 방향으로도 약간 선점
## - Dynamic Zoom: 속력이 빠를수록 줌 아웃 (2D 에서의 "FOV" = zoom)
## - Screen Shake: 트라우마(0..1) 모델. 흔들림 = trauma² × 노이즈 → 작은 충격은 미세하게, 큰 충격은 강하게
## - 줌 펀치 / 방향 킥: 감쇠 스프링으로 순간 충격 후 자연스럽게 복귀
## 연출 트리거는 GameEvents 시그널을 구독해 받는다 (게임플레이 코드와 분리).

@export var target_path: NodePath

@export_group("Follow")
@export var follow_sharpness: float = 9.0

@export_group("Lead Ahead")
@export var lead_time: float = 0.28
@export var max_lead: Vector2 = Vector2(260, 150)
@export var lead_sharpness: float = 4.0
## 조준 방향(마우스) 쪽 추가 선점 비율과 상한
@export var aim_lead_weight: float = 0.18
@export var max_aim_lead: float = 120.0

@export_group("Dynamic Zoom")
## 기본 줌. 2.0 이면 화면이 타일 그림 320×180점(INARI 와 같은 해상도) — 굵은 픽셀 주인공을 쓸 때 시험해 봄
@export var base_zoom: float = 2.0
## 최고 속력 구간의 줌 (작을수록 넓게 보임)
@export var fast_zoom: float = 1.45
@export var zoom_speed_start: float = 350.0
@export var zoom_speed_full: float = 1300.0
@export var zoom_sharpness: float = 3.0

@export_group("Shake")
@export var max_shake_offset: Vector2 = Vector2(22, 16)
@export var max_shake_roll: float = 0.045
## 초당 트라우마 감소량
@export var trauma_decay: float = 1.6
@export var shake_frequency: float = 28.0

@export_group("Punch Springs")
@export var spring_stiffness: float = 260.0
@export var spring_damping: float = 18.0

var trauma: float = 0.0

var _target: Node2D
var _focus: Vector2 = Vector2.ZERO
var _lead: Vector2 = Vector2.ZERO
var _zoom_level: float = 2.0
var _punch_zoom: float = 0.0
var _punch_zoom_velocity: float = 0.0
var _kick: Vector2 = Vector2.ZERO
var _kick_velocity: Vector2 = Vector2.ZERO
var _noise := FastNoiseLite.new()
var _time: float = 0.0


func _ready() -> void:
	process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS  # 플레이어(물리)와 같은 틱에서 갱신 → 떨림 방지
	position_smoothing_enabled = false
	ignore_rotation = false  # 롤 흔들림 적용
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.seed = randi()
	_noise.frequency = 1.0
	_zoom_level = base_zoom
	_target = get_node_or_null(target_path) as Node2D
	GameEvents.shot_fired.connect(_on_shot_fired)
	GameEvents.speed_barrier_broken.connect(_on_speed_barrier_broken)
	GameEvents.enemy_killed.connect(_on_enemy_killed)
	GameEvents.multi_kill.connect(_on_multi_kill)
	GameEvents.player_died.connect(_on_player_died)
	GameEvents.player_damaged.connect(_on_player_damaged)
	GameEvents.player_landed.connect(_on_player_landed)
	GameEvents.player_respawned.connect(snap_to_target)
	snap_to_target()
	make_current()


## 보간 없이 즉시 대상 위치로 (시작/리스폰)
func snap_to_target() -> void:
	if not is_instance_valid(_target):
		return
	_lead = Vector2.ZERO
	_focus = _target.global_position
	_kick = Vector2.ZERO
	_kick_velocity = Vector2.ZERO
	global_position = _focus
	reset_smoothing()


## 흔들림 추가 (0..1 누적, 상한 1)
func add_trauma(amount: float) -> void:
	# 설정의 화면 흔들림 세기 (0 이면 흔들리지 않음)
	trauma = clampf(trauma + amount * Settings.screen_shake, 0.0, 1.0)


## 순간 줌 충격: 양수 = 줌 인, 음수 = 줌 아웃. 스프링이 원래 값으로 되돌린다.
func punch_zoom(amount: float) -> void:
	_punch_zoom_velocity += amount * spring_stiffness * 0.08


## 방향성 킥: 화면을 direction 쪽으로 순간적으로 밀었다가 복귀
func kick(direction: Vector2, strength: float) -> void:
	if direction.length_squared() > 0.0:
		_kick_velocity += direction.normalized() * strength * 20.0


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_target):
		return
	var velocity := _target_velocity()

	# ── Lead Ahead ──
	var desired_lead := Vector2(
		clampf(velocity.x * lead_time, -max_lead.x, max_lead.x),
		clampf(velocity.y * lead_time, -max_lead.y, max_lead.y))
	var aim := _target.get_global_mouse_position() - _target.global_position
	desired_lead += (aim * aim_lead_weight).limit_length(max_aim_lead)
	_lead = _lead.lerp(desired_lead, 1.0 - exp(-lead_sharpness * delta))
	_focus = _focus.lerp(_target.global_position + _lead, 1.0 - exp(-follow_sharpness * delta))

	# ── Dynamic Zoom ──
	var speed_t := clampf(inverse_lerp(zoom_speed_start, zoom_speed_full, velocity.length()), 0.0, 1.0)
	var target_zoom := lerpf(base_zoom, fast_zoom, smoothstep(0.0, 1.0, speed_t))
	_zoom_level = lerpf(_zoom_level, target_zoom, 1.0 - exp(-zoom_sharpness * delta))

	# ── 스프링 (반암시적 오일러): a = -k·x - c·v ──
	_punch_zoom_velocity += (-spring_stiffness * _punch_zoom - spring_damping * _punch_zoom_velocity) * delta
	_punch_zoom += _punch_zoom_velocity * delta
	_kick_velocity += (-spring_stiffness * _kick - spring_damping * _kick_velocity) * delta
	_kick += _kick_velocity * delta
	var z := maxf(0.25, _zoom_level + _punch_zoom)
	zoom = Vector2(z, z)

	# ── Screen Shake (trauma²) ──
	trauma = maxf(0.0, trauma - trauma_decay * delta)
	_time += delta
	var shake := trauma * trauma
	var n := _time * shake_frequency
	offset = Vector2(
		max_shake_offset.x * shake * _noise.get_noise_2d(n, 0.0),
		max_shake_offset.y * shake * _noise.get_noise_2d(0.0, n))
	rotation = max_shake_roll * shake * _noise.get_noise_2d(n, 100.0)
	global_position = _focus + _kick


func _target_velocity() -> Vector2:
	if _target is CharacterBody2D:
		return (_target as CharacterBody2D).velocity
	return Vector2.ZERO


# ───────────────────────────── 이벤트 → 연출 ─────────────────────────────

func _on_shot_fired(origin: Vector2, hit_point: Vector2, _hit_enemy: bool) -> void:
	add_trauma(0.22)
	kick(origin - hit_point, 11.0)  # 사격 반대 방향으로 화면이 밀렸다 복귀 → 반동감


func _on_speed_barrier_broken(_speed: float) -> void:
	add_trauma(0.3)
	punch_zoom(-0.3)


func _on_enemy_killed(_enemy: Node2D, _position: Vector2) -> void:
	add_trauma(0.55)
	punch_zoom(0.24)
	if _target is Player:  # 탄이 날아간 쪽으로 화면을 한 번 더 민다 → 꽂히는 느낌
		kick((_target as Player).rifle.aim_direction, 9.0)


## 한 발에 여럿: 더 세게
func _on_multi_kill(count: int, _position: Vector2) -> void:
	add_trauma(0.25 + 0.1 * float(count))
	punch_zoom(0.32)


func _on_player_died(_position: Vector2) -> void:
	add_trauma(0.6)
	punch_zoom(0.3)


func _on_player_damaged(amount: int, _hp: int, _position: Vector2) -> void:
	add_trauma(clampf(0.2 + 0.1 * float(amount), 0.0, 0.5))


func _on_player_landed(impact_speed: float) -> void:
	if impact_speed > 600.0:
		add_trauma(clampf((impact_speed - 600.0) / 1500.0, 0.05, 0.2))
