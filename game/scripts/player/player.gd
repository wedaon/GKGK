class_name Player
extends CharacterBody2D
## 플레이어 본체: 입력 수집, 이동 모터(가속/중력), 점프 타이머(코요테·버퍼), 반동 이동,
## HP·피격·무적, 사망/리스폰, 안전장치.
## "어떤 행동을 할지"는 상태(scripts/player/states)가 결정하고, 여기서는 그 재료를 제공한다.
##
## 물리 틱 순서 (_physics_process):
##   입력 → 저격총(조준/사격/반동) → 상태.physics_update(속도 결정) → 속도 정제
##   → move_and_slide → 상태.post_physics_update → 타이머/이벤트 → 안전 검사 → 표현

signal died
signal respawned
signal hp_changed(hp: int, max_hp: int)

## 스프라이트가 없을 때 대체 도형의 상태별 색
const STATE_COLORS := {
	&"Idle": Color(0.91, 0.91, 0.91),
	&"Run": Color(0.49, 0.85, 0.57),
	&"Jump": Color(1.0, 0.82, 0.4),
	&"Fall": Color(0.97, 0.55, 0.42),
	&"Hurt": Color(1.0, 0.35, 0.35),
	&"Dead": Color(0.45, 0.45, 0.5),
}
## 스프라이트 규격 (정사각 프레임 가로 스트립, 오른쪽을 봄, 크기는 Visual.frame_size). 몸을 두 층으로 나눠 그린다:
##   하체  assets/sprites/player/<이름>.png        다리·꼬리. 이동 상태를 따른다 (조준 방향과 무관)
##   상체  assets/sprites/player/upper/<이름>.png  머리·몸통·팔·총. 조준 구간을 따르고, 골반을 축으로 돌아 총이 조준선을 따라간다
const LOWER_ANIMATIONS := {
	&"idle": {"fps": 5.0, "loop": true},
	&"run": {"fps": 12.0, "loop": true},
	&"jump": {"fps": 8.0, "loop": false},
	&"fall": {"fps": 8.0, "loop": true},
	## 질주: 온몸이 한 그림 (총을 낮게 들고 몸을 숙여 달림). 쏘지 않고 보는 쪽으로 달릴 때만 쓰고 상체 층은 숨긴다
	&"sprint": {"fps": 14.0, "loop": true},
	## 온몸 한 장 그림(상체 층 없음)일 때만 쓰는 자세: 조준 5방향, 사격(발사 → 복귀 2장 = 0.25초), 피격
	&"aim_u2": {"fps": 1.0, "loop": true},
	&"aim_u1": {"fps": 1.0, "loop": true},
	&"aim": {"fps": 1.0, "loop": true},
	&"aim_d1": {"fps": 1.0, "loop": true},
	&"aim_d2": {"fps": 1.0, "loop": true},
	&"shoot": {"fps": 8.0, "loop": false},
	&"hurt": {"fps": 1.0, "loop": false},
}
## 온몸 그림의 조준 자세 (아래 45° → 수평 → 위 45°). 조준 각도에 가장 가까운 그림을 고른다 (경계는 그 사이 ±11.25°, ±33.75°)
const WHOLE_AIM_ANIMATIONS: Array[StringName] = [&"aim_d2", &"aim_d1", &"aim", &"aim_u1", &"aim_u2"]
## 상체 동작. aim · shoot 은 조준 구간마다 따로 있다 (뒤에 _high / _low).
## shoot 은 발사→반동→복귀 3장 → 12fps = shoot_animation_time 0.25초와 같은 길이
const UPPER_ANIMATIONS := {
	&"aim": {"fps": 1.0, "loop": true},
	&"shoot": {"fps": 12.0, "loop": false},
}
## 피격: 찡그린 얼굴 한 장 (조준 구간과 무관)
const UPPER_HURT := &"hurt"
## 이동 상태 → 하체 동작. 피격으로 밀려날 때는 떠 있는 다리, 사망은 서 있는 다리 그대로.
const STATE_ANIMATIONS := {
	&"Idle": &"idle", &"Run": &"run", &"Jump": &"jump", &"Fall": &"fall",
	&"Hurt": &"fall", &"Dead": &"idle",
}

## 조준 각도 구간 (수평에서 위로 +). 이 구간으로 상체의 조준 자세 그림을 고른다.
enum AimBand { HIGH, LEVEL, LOW }
## 구간별 상체 그림의 총열 각도 (도). 실제 조준 각도와의 차이만큼 상체를 돌린다.
const AIM_ART_DEG := {AimBand.HIGH: 22.0, AimBand.LEVEL: 0.0, AimBand.LOW: -30.0}
## 이 각도 이상 위를 보면 HIGH, 이 각도 이하로 아래를 보면 LOW (도).
## 그림의 총열 각도의 중간값이라, 어느 각도든 가장 가까운 그림이 나온다 (상체를 가장 적게 돌려도 된다).
const AIM_HIGH_DEG := 11.0
const AIM_LOW_DEG := -15.0
## 조준 각도와 그림의 총열 각도의 차이를 상체와 총이 나눠 돈다. 상체는 그 가운데 이 비율만, 이 한계(도)까지만
## 기울고, 나머지는 총이 어깨를 축으로 돈다 — 상체가 허리에서 크게 꺾이면 다리와 따로 노는 것처럼 보이기 때문이다.
const UPPER_TILT_SHARE := 0.5
const UPPER_TILT_LIMIT_DEG := 22.0
## 총이 상체보다 더 돌 수 있는 한계 (도). 위: 22°(그림) + 22°(상체) + 46°(총) = 90°, 아래: -30° - 22° - 38° = -90°
const GUN_TILT_LIMIT_DEG := 46.0
## 자세 그림별 총 회전축(어깨): 프레임 가운데에서 잰 위치 (그림 px)
const GUN_PIVOTS := {AimBand.HIGH: Vector2(8, 84), AimBand.LEVEL: Vector2(20, 82), AimBand.LOW: Vector2(12, 90)}
## 달릴 때 상체가 걸음에 맞춰 들썩이는 높이 (그림 px, 하체 run 프레임별: 디딤 → 박참 → 공중 ×2)
const RUN_UPPER_BOB := [0.0, -3.0, -6.0, 0.0, -3.0, -6.0]
## 달릴 때 상체가 가는 쪽으로 숙이는 각도 (도). 총은 그만큼 반대로 돌아 조준은 그대로다
const RUN_LEAN_DEG := 5.0
## 서 있을 때 숨쉬기: 상체가 오르내리는 폭 (그림 px) 과 빠르기 (rad/s)
const BREATH_HEIGHT := 1.5
const BREATH_SPEED := 2.4
## 피격 순간 상체가 뒤로 젖혀지는 각도 (도), 그 자세와 붉은 번쩍임이 풀리는 시간 (초, Hurt 경직과 같은 길이)
const HURT_TILT_DEG := 18.0
const HURT_FLASH_TIME := 0.25
const HURT_TINT := Color(1.0, 0.45, 0.45)
## 구간 경계에서 그림이 떨리지 않도록, 이미 들어간 구간은 이만큼 더 지나야 벗어난다 (도)
const AIM_BAND_HYSTERESIS_DEG := 3.0
## 구간별 파일 이름 접미사
const AIM_BAND_SUFFIXES := {AimBand.HIGH: "_high", AimBand.LEVEL: "", AimBand.LOW: "_low"}


## 조준 방향 → 수평 기준 각도(도, 위로 +). 좌우는 몸을 뒤집어 처리하므로 x 는 절댓값으로 본다.
static func aim_degrees(direction: Vector2) -> float:
	return rad_to_deg(atan2(-direction.y, absf(direction.x)))


## 조준 방향 → 각도 구간. current 를 주면 그 구간에 머무는 쪽으로 여유(히스테리시스)를 둔다.
static func aim_band(direction: Vector2, current: int = -1) -> AimBand:
	var degrees := aim_degrees(direction)
	var high := AIM_HIGH_DEG - (AIM_BAND_HYSTERESIS_DEG if current == AimBand.HIGH else 0.0)
	var low := AIM_LOW_DEG + (AIM_BAND_HYSTERESIS_DEG if current == AimBand.LOW else 0.0)
	if current == AimBand.LEVEL:
		high += AIM_BAND_HYSTERESIS_DEG
		low -= AIM_BAND_HYSTERESIS_DEG
	if degrees >= high:
		return AimBand.HIGH
	if degrees <= low:
		return AimBand.LOW
	return AimBand.LEVEL


## 조준 각도(도, 위로 +)와 구간 → 그 구간 그림의 상체를 얼마나 기울일지 (도, 위로 +)
static func upper_tilt_degrees(aim_deg: float, band: AimBand) -> float:
	return clampf((aim_deg - float(AIM_ART_DEG[band])) * UPPER_TILT_SHARE, -UPPER_TILT_LIMIT_DEG, UPPER_TILT_LIMIT_DEG)


## 상체가 기운 뒤 남은 각도 = 총이 어깨를 축으로 더 돌 양 (도, 위로 +). body_deg 는 상체가 실제로 기운 각도.
## 총열 각도 = 그림 각도 + 상체 + 총 = 조준 각도 (한계 안에서)
static func gun_tilt_degrees(aim_deg: float, band: AimBand, body_deg: float) -> float:
	return clampf(aim_deg - float(AIM_ART_DEG[band]) - body_deg, -GUN_TILT_LIMIT_DEG, GUN_TILT_LIMIT_DEG)


## 상체 애니메이션 전체 목록: 구간별 이름(aim, aim_high, shoot_low …) + hurt
static func upper_animation_specs() -> Dictionary:
	var specs := {UPPER_HURT: {"fps": 1.0, "loop": false}}
	for base in UPPER_ANIMATIONS:
		for band in AIM_BAND_SUFFIXES:
			specs[StringName(String(base) + String(AIM_BAND_SUFFIXES[band]))] = UPPER_ANIMATIONS[base]
	return specs

@export_group("Run")
@export var max_run_speed: float = 260.0
@export var ground_acceleration: float = 2800.0
## 진행 방향 반대로 입력했을 때의 가속 (빠른 방향 전환)
@export var ground_turn_acceleration: float = 4200.0
@export var ground_deceleration: float = 3200.0
@export var air_acceleration: float = 1800.0
@export var air_deceleration: float = 700.0
## 공중에서 최고속도를 넘는 속도(반동 등)를 줄이는 완만한 감속 → 반동 모멘텀 보존
@export var air_overspeed_deceleration: float = 220.0

@export_group("Jump")
## 점프 최고 높이(px)와 정점 도달 시간(s) → 중력/초기속도를 역산한다
@export var jump_height: float = 112.0
@export var time_to_apex: float = 0.38
## 점프 키를 일찍 떼면 상승 중 중력 배율 (가변 점프 높이)
@export var jump_cut_gravity_multiplier: float = 2.6
@export var fall_gravity_multiplier: float = 1.5
## 정점 부근(|vy| < 임계값)에서 점프 키를 누르고 있으면 중력을 줄여 체공감을 준다
@export var apex_speed_threshold: float = 60.0
@export var apex_gravity_multiplier: float = 0.55
@export var max_fall_speed: float = 820.0
## 발판을 벗어난 뒤에도 점프를 허용하는 시간
@export var coyote_time: float = 0.1
## 착지 직전에 누른 점프를 기억하는 시간
@export var jump_buffer_time: float = 0.12

@export_group("Health")
@export var max_hp: int = 10
## 피격 후 무적 시간 (연속 피격 방지)
@export var invulnerable_time: float = 0.8
## 구덩이에 빠졌을 때 피해. HP 가 남으면 마지막으로 서 있던 발판으로 복귀
@export var pit_damage: int = 2

@export_group("Combat")
## 사격 애니메이션을 이동 애니메이션 위에 유지하는 시간
@export var shoot_animation_time: float = 0.25

@export_group("Safety")
## 어떤 경우에도 넘지 않는 절대 속력 상한 (수치 폭주 방지)
@export var max_speed_cap: float = 3200.0
## 이 y 좌표 아래로 떨어지면 구덩이 처리
@export var kill_plane_y: float = 4000.0
## 속도 돌파 이벤트 임계 속력 (카메라 연출용)
@export var speed_barrier: float = 950.0

@onready var state_machine: StateMachine = $StateMachine
@onready var rifle: SniperRifle = $SniperRifle
@onready var visual: CharacterVisual = $Visual
@onready var _hurt_size: Vector2 = ($CollisionShape2D.shape as RectangleShape2D).size

## 역산된 중력 가속도 (px/s²)와 점프 초기 속도 (px/s)
var gravity: float = 0.0
var jump_velocity: float = 0.0

## 이번 틱 입력 (정제 완료)
var input_x: float = 0.0
var jump_held: bool = false

var facing: int = 1
var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
## 현재 체공이 플레이어 점프로 시작됐는지 (점프 컷/정점 체공은 이때만 적용)
var from_jump: bool = false

var hp: int = 10
var invulnerable_timer: float = 0.0
var deaths: int = 0

## 리스폰 위치 (몸 중심). 체크포인트를 지나면 갱신된다.
var spawn_position: Vector2 = Vector2.ZERO
## 마지막 move_and_slide 직전 속도 (착지 충격량 등)
var pre_move_velocity: Vector2 = Vector2.ZERO

var _was_on_floor: bool = false
var _barrier_armed: bool = true
var _shoot_anim_left: float = 0.0
## 지금 그리고 있는 조준 구간. 사격 애니메이션 동안은 쏜 순간의 구간에 묶어 둔다 (중간에 바뀌면 발사 장면이 다시 나오므로)
var _aim_band: AimBand = AimBand.LEVEL
## 숨쉬기 위상
var _breath: float = 0.0
## 구덩이에 빠졌을 때 돌아갈 마지막 안전 위치 (땅을 밟고 있던 곳)
var _last_safe_position: Vector2 = Vector2.ZERO


func _ready() -> void:
	add_to_group(&"player")
	floor_snap_length = 4.0
	_derive_jump_physics()
	hp = max_hp
	spawn_position = global_position
	_last_safe_position = global_position
	visual.setup(LOWER_ANIMATIONS, upper_animation_specs())
	rifle.setup(self)
	rifle.fired.connect(_on_rifle_fired)
	state_machine.state_changed.connect(_on_state_changed)
	state_machine.start(self)


## 등가속도 운동: 정점에서 v=0 이므로 v0 = g·t, h = ½·g·t²  ⇒  g = 2h/t²,  v0 = 2h/t
func _derive_jump_physics() -> void:
	var h := maxf(jump_height, 1.0)
	var t := maxf(time_to_apex, 0.01)
	gravity = 2.0 * h / (t * t)
	jump_velocity = 2.0 * h / t


func _physics_process(delta: float) -> void:
	_read_input()
	rifle.physics_update(delta)
	state_machine.physics_update(delta)
	_sanitize_velocity()
	pre_move_velocity = velocity
	move_and_slide()
	state_machine.post_physics_update(delta)
	_update_timers(delta)
	_emit_movement_events()
	_enforce_safety()
	_update_visual(delta)


# ───────────────────────────── 입력 ─────────────────────────────

func _read_input() -> void:
	input_x = clampf(Input.get_axis(&"move_left", &"move_right"), -1.0, 1.0)
	if not is_finite(input_x):
		input_x = 0.0
	jump_held = Input.is_action_pressed(&"jump")
	if Input.is_action_just_pressed(&"jump"):
		queue_jump()
	if Input.is_action_just_pressed(&"respawn"):
		respawn()


## 점프 입력을 버퍼에 넣는다 (키 입력 또는 테스트/AI 에서 호출)
func queue_jump() -> void:
	jump_buffer_timer = jump_buffer_time


# ───────────────────────────── 이동 모터 (상태들이 호출) ─────────────────────────────

## 수평 가속/감속. control(0..1)은 제어 비율.
func apply_horizontal(delta: float, airborne: bool, control: float = 1.0) -> void:
	var overspeed := absf(velocity.x) > max_run_speed
	var rate: float
	if is_zero_approx(input_x):
		if airborne and overspeed:
			rate = air_overspeed_deceleration
		else:
			rate = air_deceleration if airborne else ground_deceleration
		velocity.x = move_toward(velocity.x, 0.0, rate * control * delta)
		return

	var input_dir := signf(input_x)
	var vel_dir := signf(velocity.x)
	if overspeed and vel_dir == input_dir:
		# 같은 방향으로 최고속도를 넘는 속도(반동 가속)는 급제동하지 않는다
		rate = air_overspeed_deceleration if airborne else ground_deceleration
	elif vel_dir != 0.0 and vel_dir != input_dir:
		rate = air_acceleration if airborne else ground_turn_acceleration
	else:
		rate = air_acceleration if airborne else ground_acceleration
	velocity.x = move_toward(velocity.x, input_x * max_run_speed, rate * control * delta)


## 중력 적용: 점프 컷(가변 높이), 정점 체공, 낙하 가속, 최대 낙하 속도.
func apply_gravity(delta: float, multiplier: float = 1.0) -> void:
	var g := gravity * multiplier
	var near_apex := absf(velocity.y) < apex_speed_threshold
	if velocity.y < 0.0:
		if from_jump and not jump_held:
			g *= jump_cut_gravity_multiplier
		elif from_jump and near_apex:
			g *= apex_gravity_multiplier
	elif from_jump and jump_held and near_apex:
		g *= apex_gravity_multiplier
	else:
		g *= fall_gravity_multiplier
	if velocity.y < max_fall_speed:
		velocity.y = minf(velocity.y + g * delta, max_fall_speed)


func has_buffered_jump() -> bool:
	return jump_buffer_timer > 0.0


## 지상이거나 코요테 시간 안이면 지상 점프 가능
func can_ground_jump() -> bool:
	return is_on_floor() or coyote_timer > 0.0


func perform_jump() -> void:
	velocity.y = -jump_velocity
	jump_buffer_timer = 0.0
	coyote_timer = 0.0  # 코요테로 한 번 뛰면 재사용 불가 (이중 점프 방지)
	from_jump = true
	GameEvents.player_jumped.emit()


## 지금 체크포인트(리스폰 지점)의 발 위치 — 저장용
func checkpoint_feet() -> Vector2:
	return spawn_position + Vector2(0.0, _hurt_size.y * 0.5)


func is_moving_on_ground() -> bool:
	return not is_zero_approx(input_x) or absf(velocity.x) > 5.0


func get_ground_state_name() -> StringName:
	return &"Run" if is_moving_on_ground() else &"Idle"


func get_air_state_name() -> StringName:
	return &"Jump" if velocity.y < 0.0 else &"Fall"


## 지상/공중 여부에 맞는 기본 이동 상태 이름
func get_locomotion_state_name() -> StringName:
	if is_on_floor() and velocity.y >= 0.0:
		return get_ground_state_name()
	return get_air_state_name()


# ───────────────────────────── 반동 이동 (저격총이 호출) ─────────────────────────────

## 땅에서 수평에 가까운 사격: 뒤로 미끄러지기만 한다(몸이 뜨지 않음).
func recoil_slide(push_x: float) -> void:
	if not is_dead():
		velocity.x += push_x


## 반동 발사: push_dir(단위벡터, 조준 반대 방향) 쪽 속도 성분을 최소 speed 로 만든다.
##   along = v·d (투영)  →  v' = (v - d·along) + d·max(along, speed)
## - 반대로 움직이던 성분(along < 0, 예: 낙하 중 아래로 사격)은 지우고 speed 로 바꾼다 → 항상 확실히 튕긴다.
## - 이미 그 방향으로 더 빠르면(along > speed) 그대로 둔다 → 점프와 반동이 겹쳐 무한히 쌓이지 않는다.
func recoil_launch(push_dir: Vector2, speed: float) -> void:
	if is_dead() or push_dir.length_squared() < 0.0001:
		return
	var along := velocity.dot(push_dir)
	velocity = velocity - push_dir * along + push_dir * maxf(along, speed)
	from_jump = false  # 점프 컷/정점 체공 규칙은 플레이어 점프에만 적용
	coyote_timer = 0.0  # 반동으로 뜬 직후 코요테 점프로 높이를 겹치지 못하게
	GameEvents.recoil_launched.emit(velocity)


# ───────────────────────────── HP / 피격 / 사망 / 리스폰 ─────────────────────────────

func is_dead() -> bool:
	return state_machine.is_in(&"Dead")


func is_invulnerable() -> bool:
	return invulnerable_timer > 0.0


## 피해를 받는다. 무적 중이거나 이미 죽었으면 무시하고 false.
## HP 가 남으면 Hurt(넉백·경직) + 무적, 0 이 되면 사망.
func take_damage(amount: int, from_direction: Vector2 = Vector2.ZERO) -> bool:
	if amount <= 0 or is_dead() or is_invulnerable():
		return false
	_set_hp(hp - amount)
	GameEvents.player_damaged.emit(amount, hp, global_position)
	if hp <= 0:
		die(from_direction)
	else:
		invulnerable_timer = invulnerable_time
		state_machine.force_transition(&"Hurt", {"direction": from_direction})
	return true


## 즉사 (HP 0). from_direction 은 피격 방향(넉백용).
func die(from_direction: Vector2 = Vector2.ZERO) -> void:
	if is_dead():
		return
	deaths += 1
	_set_hp(0)
	state_machine.force_transition(&"Dead", {"direction": from_direction})
	died.emit()
	GameEvents.player_died.emit(global_position)


## 피격 판정 사각형 (전역 좌표)
func get_hurtbox_rect() -> Rect2:
	return Rect2(global_position - _hurt_size * 0.5, _hurt_size)


## 발 위치(타일 바닥) 기준으로 리스폰 지점을 갱신한다.
func set_checkpoint_feet(feet: Vector2) -> void:
	spawn_position = feet - Vector2(0.0, _hurt_size.y * 0.5)


func respawn() -> void:
	_teleport(spawn_position)
	_last_safe_position = spawn_position
	from_jump = false
	invulnerable_timer = 0.0
	_set_hp(max_hp)
	rifle.reset()
	state_machine.force_transition(&"Idle")
	respawned.emit()
	GameEvents.player_respawned.emit()


## 구덩이: 피해를 받고 HP 가 남으면 마지막 안전 발판으로 복귀 (무적 중이어도 피해는 들어간다)
func _fall_into_pit() -> void:
	_set_hp(hp - pit_damage)
	GameEvents.player_damaged.emit(pit_damage, hp, global_position)
	if hp <= 0:
		die()
		return
	_teleport(_last_safe_position)
	invulnerable_timer = invulnerable_time
	state_machine.force_transition(&"Idle")


func _teleport(to: Vector2) -> void:
	global_position = to
	velocity = Vector2.ZERO
	# 순간이동 직후 is_on_floor() 는 이전 이동 결과라서 1틱 동안 Fall 로 깜빡인다 → 바닥 상태 즉시 갱신
	apply_floor_snap()
	coyote_timer = 0.0
	jump_buffer_timer = 0.0


func _set_hp(value: int) -> void:
	var clamped := clampi(value, 0, max_hp)
	if clamped != hp:
		hp = clamped
		hp_changed.emit(hp, max_hp)


# ───────────────────────────── 틱 후처리 ─────────────────────────────

func _sanitize_velocity() -> void:
	if not velocity.is_finite():
		push_warning("[Player] 비정상 속도 감지 → 0 으로 초기화")
		velocity = Vector2.ZERO
	velocity = velocity.limit_length(max_speed_cap)


func _update_timers(delta: float) -> void:
	var on_floor := is_on_floor()
	if on_floor:
		coyote_timer = coyote_time
		if not is_dead() and not state_machine.is_in(&"Hurt") and has_full_footing():
			_last_safe_position = global_position
	else:
		coyote_timer = maxf(0.0, coyote_timer - delta)
	jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)
	invulnerable_timer = maxf(0.0, invulnerable_timer - delta)


## 두 발이 모두 바닥을 딛고 있는지. 발판 끝에 한쪽만 걸친 자리(몸 대부분이 구덩이 위)는 false.
## 구덩이에서 돌아올 자리로는 이런 곳만 기억한다 — 끝에 걸친 자리로 돌아오면 다시 떨어지기 때문이다.
func has_full_footing() -> bool:
	var space := get_world_2d().direct_space_state
	for side: float in [-1.0, 1.0]:
		var foot := global_position + Vector2(side * (_hurt_size.x * 0.5 - 1.0), _hurt_size.y * 0.5 - 2.0)
		var query := PhysicsRayQueryParameters2D.create(foot, foot + Vector2(0.0, 8.0), collision_mask, [get_rid()])
		if space.intersect_ray(query).is_empty():
			return false
	return true


func _emit_movement_events() -> void:
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor:
		from_jump = false
		GameEvents.player_landed.emit(maxf(pre_move_velocity.y, 0.0))
	_was_on_floor = on_floor

	var speed := velocity.length()
	if _barrier_armed and speed >= speed_barrier:
		_barrier_armed = false
		GameEvents.speed_barrier_broken.emit(speed)
	elif not _barrier_armed and speed < speed_barrier * 0.75:
		_barrier_armed = true  # 히스테리시스: 충분히 느려진 뒤에만 다시 발동


func _enforce_safety() -> void:
	if not global_position.is_finite():
		respawn()
	elif global_position.y > kill_plane_y and not is_dead():
		_fall_into_pit()


# ───────────────────────────── 표현 ─────────────────────────────

func _on_state_changed(_from: StringName, to: StringName) -> void:
	visual.set_fallback_color(STATE_COLORS.get(to, Color.WHITE))


func _on_rifle_fired(_origin: Vector2, _hit_point: Vector2, _kills: int) -> void:
	_shoot_anim_left = shoot_animation_time
	_aim_band = aim_band(rifle.aim_direction)
	visual.play_upper(_band_animation(&"shoot"), true)


## 상체 동작 이름 → 지금 조준 구간의 그림 이름 (aim → aim_high 등)
func _band_animation(base: StringName) -> StringName:
	return StringName(String(base) + String(AIM_BAND_SUFFIXES[_aim_band]))


## 상체를 하체 동작에 맞춰 오르내리게 할 높이 (그림 px, 위가 -): 달릴 때는 걸음마다, 서 있을 때는 숨쉬듯
func _upper_bob(delta: float) -> float:
	_breath += delta * BREATH_SPEED
	if is_dead() or not visual.has_sprites:
		return 0.0
	if state_machine.is_in(&"Run"):
		return float(RUN_UPPER_BOB[visual.sprite.frame % RUN_UPPER_BOB.size()])
	if state_machine.is_in(&"Idle"):
		return -BREATH_HEIGHT * (0.5 + 0.5 * sin(_breath))
	return 0.0


func _update_visual(delta: float) -> void:
	_shoot_anim_left = maxf(0.0, _shoot_anim_left - delta)
	if not is_dead():
		# 저격 게임이므로 몸은 항상 조준 방향을 본다
		var aim_dx := rifle.aim_point.x - global_position.x
		if absf(aim_dx) > 2.0:
			facing = 1 if aim_dx > 0.0 else -1
	visual.set_facing(facing)
	# 무적 중 깜빡임 (0.06초 간격)
	var blink := is_invulnerable() and not is_dead() and int(invulnerable_timer / 0.06) % 2 == 0
	var hurt := state_machine.is_in(&"Hurt")
	var shooting := _shoot_anim_left > 0.0 and not is_dead() and not hurt
	if not shooting:
		_aim_band = aim_band(rifle.aim_direction, _aim_band)
	if not visual.has_upper and visual.has_sprites:
		_update_whole_body(hurt, shooting, blink)
		return
	# 하체는 이동 상태만 따른다 — 어디를 겨누든 다리 자세는 바뀌지 않는다.
	# 단, 쏘지 않고 바라보는 쪽으로 달릴 때는 온몸 질주 그림 (쏘는 순간 조준 자세로 돌아온다)
	var sprinting := state_machine.is_in(&"Run") and not shooting and not is_dead() \
		and absf(velocity.x) > 1.0 and signf(velocity.x) == float(facing) and visual.has_animation(&"sprint")
	visual.play(&"sprint" if sprinting else STATE_ANIMATIONS.get(state_machine.current_name(), &"idle"))
	visual.set_upper_visible(not sprinting)
	_emit_step()
	# 상체: 조준 구간에 맞는 그림을 고르고, 남는 각도만큼 골반을 축으로 돌려 총이 조준선과 나란해지게 한다
	var tilt_deg := 0.0
	var gun_deg := 0.0
	var tint := Color.WHITE
	if hurt:
		# 피격: 찡그린 얼굴로 뒤로 젖혀졌다가 돌아오고, 몸이 붉게 번쩍인다
		var recover := clampf(state_machine.time_in_state / HURT_FLASH_TIME, 0.0, 1.0)
		visual.play_upper(UPPER_HURT)
		tilt_deg = HURT_TILT_DEG * (1.0 - recover)
		tint = HURT_TINT.lerp(Color.WHITE, recover)
	else:
		visual.play_upper(_band_animation(&"shoot" if shooting else &"aim"))
		if not is_dead():
			var aim_deg := aim_degrees(rifle.aim_direction)
			tilt_deg = upper_tilt_degrees(aim_deg, _aim_band)
			if state_machine.is_in(&"Run"):
				# 가는 쪽으로 숙인다 (조준 방향과 반대로 달리면 뒤로 젖혀진다). 위로 + 이므로 앞으로 숙임은 -
				tilt_deg -= RUN_LEAN_DEG * signf(velocity.x) * float(facing)
			# 상체는 조금만 기울고, 남은 각도는 총이 어깨를 축으로 돈다
			gun_deg = gun_tilt_degrees(aim_deg, _aim_band, tilt_deg)
	visual.set_gun_pivot(GUN_PIVOTS[_aim_band])
	visual.set_upper_tilt(deg_to_rad(-tilt_deg))  # 화면 회전은 시계 방향이 +, 총구를 올리는 쪽은 -
	visual.set_gun_tilt(deg_to_rad(-gun_deg))
	visual.set_upper_shift(Vector2(0.0, _upper_bob(delta)))
	visual.modulate = Color(tint, 0.35 if blink else 1.0)


## 조준 각도(도, 위로 +) → 온몸 그림의 조준 자세 번호 (0 = 아래 45° … 4 = 위 45°)
static func whole_aim_index(aim_deg: float) -> int:
	return clampi(roundi(aim_deg / 22.5) + 2, 0, WHOLE_AIM_ANIMATIONS.size() - 1)


## 상체 층이 없는 그림(온몸 한 장): 이동 상태와 조준 각도로 그림 한 장을 고른다.
## 서 있을 때는 조준 5방향, 달리기·점프·낙하는 총을 수평으로 든 그림, 수평 근처로 쏠 때만 사격 그림.
func _update_whole_body(hurt: bool, shooting: bool, blink: bool) -> void:
	var tint := Color.WHITE
	var anim: StringName
	if hurt:
		anim = &"hurt"
		tint = HURT_TINT.lerp(Color.WHITE, clampf(state_machine.time_in_state / HURT_FLASH_TIME, 0.0, 1.0))
	elif state_machine.is_in(&"Run"):
		anim = &"run"
	elif state_machine.is_in(&"Jump"):
		anim = &"jump"
	elif state_machine.is_in(&"Fall"):
		anim = &"fall"
	else:
		anim = WHOLE_AIM_ANIMATIONS[whole_aim_index(aim_degrees(rifle.aim_direction))]
		if shooting and anim == &"aim":
			anim = &"shoot"
	visual.play(anim)
	_emit_step()
	visual.modulate = Color(tint, 0.35 if blink else 1.0)


## 달리기 그림에서 발이 땅에 닿는 칸 (6칸 중 0·3)
const STEP_FRAMES := [0, 3]
var _last_step_frame := -1


## 달리는 중 발 디딤 칸에 새로 들어섰으면 발소리 신호
func _emit_step() -> void:
	if not visual.has_sprites or not state_machine.is_in(&"Run") or not is_on_floor():
		_last_step_frame = -1
		return
	var frame := visual.sprite.frame
	if frame != _last_step_frame and frame in STEP_FRAMES:
		GameEvents.player_stepped.emit()
	_last_step_frame = frame

