class_name SniperRifle
extends Node2D
## 저격총 (공격 + 반동 이동): 마우스 조준 → 레이저 조준선 → 히트스캔 사격 → 볼트액션 장전 시간.
## 쏠 때마다 조준 반대 방향으로 튕겨 나가므로 이동 수단으로도 쓴다 (_apply_recoil_movement 참고).
## - 탄은 즉시 판정(레이캐스트)이고, 예광탄 선은 연출용이다.
## - 레이는 총구가 아니라 어깨(플레이어 몸 안)에서 시작한다. 벽에 붙어 벽 쪽을 쏘면 총구가
##   벽 속에 들어가는데, 레이가 벽 안에서 시작하면 그 벽을 무시해 버리기 때문이다(벽 관통 버그 방지).
## - 한 발이 맞힐 수 있는 적은 max_targets 명 (일렬이면 관통). 벽은 항상 막는다.

signal fired(origin: Vector2, hit_point: Vector2, kills: int)

const LASER_READY := Color(1.0, 0.18, 0.22, 0.45)
const LASER_COOLING := Color(1.0, 0.18, 0.22, 0.12)
## 네온 레이저: 진한 붉은 반투명 외곽(굵게) 위에 밝은 분홍·흰 중심(얇게)을 겹친다
const LASER_GLOW := Color(0.78, 0.04, 0.16)
const LASER_CORE := Color(1.0, 0.8, 0.88)
const LASER_GLOW_WIDTH := 5.0
const LASER_CORE_WIDTH := 2.0
const TRACER_COLOR := Color(1.0, 0.95, 0.75)
const RETICLE_ENEMY := Color(1.0, 0.25, 0.3)
const RETICLE_DEFAULT := Color(0.85, 0.88, 0.95)

@export var max_range: float = 1600.0
## 볼트액션 장전 시간 (초). 반동 이동의 연사 간격도 이 값으로 제한된다.
## 아래로 쏘면 약 85px 떠오르고(v²/2g) 장전 동안 다시 떨어진다. 장전이 약 0.61초보다 짧으면
## 아래 연사로 계속 떠 있을 수 있으므로, 그보다 조금 긴 값으로 둔다 (0.65초 → 한 번에 약 30px 하강).
@export var cooldown: float = 0.65
## 플레이어 중심 기준 어깨(총 회전축) 위치
@export var shoulder_offset: Vector2 = Vector2(0, -6)
@export var barrel_length: float = 24.0
## 캐릭터 그림에 총이 그려져 있을 때 그 총구 위치 (플레이어 중심 기준, 오른쪽을 볼 때).
## 레이저·예광탄·총구 섬광이 여기서 나간다. 탄도 계산은 이와 무관하게 어깨에서 시작한다.
@export var sprite_muzzle_offset: Vector2 = Vector2(41.7, -6.9)
## 위·아래 조준 자세(이름이 이 접미사로 끝나는 애니메이션)의 총구 위치. 그 밖의 자세는 sprite_muzzle_offset.
## 그림에서 잰 값: 위 조준은 총구가 높고 안쪽, 아래 조준은 발 높이 근처 (피격 그림은 아래 조준 자세)
@export var sprite_muzzle_by_suffix: Dictionary = {"_high": Vector2(36.7, -18.5), "_low": Vector2(30.6, 13.2), "hurt": Vector2(30.6, 13.2)}
## 온몸 한 장 그림일 때: 애니메이션 이름별 총구 위치 (있으면 위 두 값보다 먼저 쓴다)
@export var sprite_muzzle_by_animation: Dictionary = {}
## 한 발이 맞힐 수 있는 최대 적 수 (일렬로 선 적 관통)
@export_range(1, 10) var max_targets: int = 3
## 레이캐스트 대상: world(1) | enemy(8)
@export_flags_2d_physics var hit_mask: int = 1 | 8
@export var tracer_time: float = 0.12
## 처치 순간 히트스톱(타격감 연출, 슬로모션 아님 — 그동안 시간이 완전히 멈춘다). 0 이면 끔
@export var kill_hit_stop: float = 0.085

@export_group("Recoil Movement")
## 반동 속력: 조준 반대 방향으로 튕겨 나간다 (참고: 점프 초기속도 ≈ 589)
@export var recoil_speed: float = 520.0
## 땅에서 수평에 가까운 사격은 이 비율만큼만 뒤로 미끄러진다
@export var ground_recoil_scale: float = 0.35
## 땅에서 이 값보다 아래를 겨누면(조준 방향의 y 성분) 반동으로 떠오른다. 0.34 ≈ 수평 아래 20°
@export var launch_aim_threshold: float = 0.34

var aim_point: Vector2 = Vector2.ZERO
var aim_direction: Vector2 = Vector2.RIGHT
## 조준 오버라이드 (테스트/게임패드용)
var use_aim_override: bool = false
var aim_override: Vector2 = Vector2.ZERO
## 조준선 끝 (레이 판정 지점)과 그 대상 종류: &"enemy" / &"wall" / &"none"
var sight_end: Vector2 = Vector2.ZERO
var sight_kind: StringName = &"none"
## 지금 쏘면 맞을 적들 (관통 미리보기, 머리 위 X 표식)
var sight_targets: Array[Enemy] = []
var cooldown_left: float = 0.0
var shots_fired: int = 0

var _player: Player
var _tracers: Array[Dictionary] = []


func setup(player: Player) -> void:
	_player = player
	top_level = true  # 전역 좌표로 조준선/예광탄을 그린다
	global_position = Vector2.ZERO
	z_index = 15


func reset() -> void:
	cooldown_left = 0.0
	_tracers.clear()


func shoulder_position() -> Vector2:
	return _player.global_position + shoulder_offset


func muzzle_position() -> Vector2:
	if _player.visual.has_sprites:
		var offset := sprite_muzzle_offset
		var visual := _player.visual
		var animation := String(visual.upper_sprite.animation if visual.has_upper else visual.sprite.animation)
		for suffix: String in sprite_muzzle_by_suffix:
			if animation.ends_with(suffix):
				offset = sprite_muzzle_by_suffix[suffix]
		if sprite_muzzle_by_animation.has(animation):
			offset = sprite_muzzle_by_animation[animation]
		# 상체가 조준 각도만큼 돌아가 있으므로 총구도 같이 돈다
		return _player.global_position + visual.aimed_offset(offset)
	return shoulder_position() + aim_direction * barrel_length


func can_fire() -> bool:
	return cooldown_left <= 0.0 and not _player.is_dead()


## Player._physics_process 가 상태 기계보다 먼저 호출한다.
func physics_update(delta: float) -> void:
	var was_reloading := cooldown_left > 0.0
	cooldown_left = maxf(0.0, cooldown_left - delta)
	if was_reloading and cooldown_left <= 0.0 and not _player.is_dead():
		GameEvents.rifle_reloaded.emit()
	aim_point = aim_override if use_aim_override else get_global_mouse_position()
	var to_aim := aim_point - shoulder_position()
	if to_aim.length_squared() > 1.0 and to_aim.is_finite():
		aim_direction = to_aim.normalized()
	_update_sight()
	if Input.is_action_just_pressed(&"shoot"):
		try_fire()
	for tracer in _tracers:
		tracer["t"] = float(tracer["t"]) - delta
	_tracers = _tracers.filter(func(tracer: Dictionary) -> bool: return float(tracer["t"]) > 0.0)
	queue_redraw()


## 조준 방향으로 한 발 쏜다. 장전 중이거나 사망 상태면 false.
func try_fire() -> bool:
	if not can_fire():
		return false
	var shot := trace_shot()
	var hit_point: Vector2 = shot["end"]
	var targets: Array[Enemy] = shot["targets"]
	for enemy in targets:
		enemy.take_hit(aim_direction)
	var kills := targets.size()

	cooldown_left = cooldown
	shots_fired += 1
	var muzzle := muzzle_position()
	_tracers.append({"from": muzzle, "to": hit_point, "t": tracer_time})
	_apply_recoil_movement()
	if kills > 0 and kill_hit_stop > 0.0:
		HitStop.trigger(kill_hit_stop, 0.0)
	fired.emit(muzzle, hit_point, kills)
	GameEvents.shot_fired.emit(muzzle, hit_point, kills > 0)
	if kills >= 2:
		GameEvents.multi_kill.emit(kills, hit_point)
	return true


## 탄도 계산 (사격과 조준 미리보기가 공유): 어깨에서 조준 방향으로 나아가며
## 적을 최대 max_targets 명까지 관통하고, 벽에서는 멈춘다.
## 반환: {"end": 탄이 멈춘 지점, "targets": Array[Enemy] (앞에서부터 맞는 순서)}
func trace_shot() -> Dictionary:
	var from := shoulder_position()
	var end := from + aim_direction * max_range
	var exclude: Array[RID] = [_player.get_rid()]
	var targets: Array[Enemy] = []
	var stop := end
	for i in max_targets + 1:  # 적 최대 max_targets 명 + 그 뒤 벽/허공 판정
		var hit := _raycast(from, end, exclude)
		if hit.is_empty():
			break
		var collider: Object = hit["collider"]
		var point: Vector2 = hit["position"]
		if collider is Enemy and not (collider as Enemy).is_dead():
			targets.append(collider as Enemy)
			if targets.size() >= max_targets:
				stop = point  # 최대 수에 도달하면 이 적에서 탄이 멈춘다
				break
			exclude.append((collider as Enemy).get_rid())
			from = point
			continue
		stop = point  # 벽: 탄이 멈춘다
		break
	return {"end": stop, "targets": targets}


## 반동 이동 규칙
## - 땅 + 수평에 가까운 사격: 뒤로 미끄러짐만 (몸이 뜨지 않음)
## - 땅 + 아래로 사격(launch_aim_threshold 이상): 반대 방향(위)으로 튕겨 오름 — 반동 점프
## - 공중: 횟수 제한 없이 조준 반대 방향으로 가속. 연사 간격은 장전 시간(cooldown)이 제한한다
func _apply_recoil_movement() -> void:
	var push := -aim_direction
	if _player.is_on_floor() and aim_direction.y < launch_aim_threshold:
		_player.recoil_slide(push.x * recoil_speed * ground_recoil_scale)
		return
	_player.recoil_launch(push, recoil_speed)


## 조준 미리보기: 레이저 끝과 '이번에 쏘면 맞을 적'(최대 max_targets 명)을 갱신한다.
func _update_sight() -> void:
	var shot := trace_shot()
	sight_end = shot["end"]
	sight_targets = shot["targets"]
	var at_max_range := sight_end.distance_squared_to(shoulder_position() + aim_direction * max_range) < 1.0
	if not sight_targets.is_empty():
		sight_kind = &"enemy"
	else:
		sight_kind = &"none" if at_max_range else &"wall"


func _raycast(from: Vector2, to: Vector2, exclude: Array[RID]) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(from, to, hit_mask, exclude)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	return get_world_2d().direct_space_state.intersect_ray(query)


func _draw() -> void:
	if _player == null or _player.is_dead():
		return
	var shoulder := shoulder_position()
	var muzzle := muzzle_position()
	# 총 (스프라이트가 없을 때의 간이 표현 — 캐릭터 그림에 총이 있으면 그리지 않는다)
	if not _player.visual.has_sprites:
		draw_line(shoulder, muzzle, Color(0.2, 0.22, 0.27), 4.0)
		draw_line(shoulder, muzzle, Color(0.55, 0.6, 0.68), 2.0)
	# 레이저 조준선 (네온): 굵은 반투명 외곽 + 얇은 밝은 중심. 장전 중에는 흐리게
	var ready := cooldown_left <= 0.0
	# 질주 중(총을 낮게 든 온몸 그림)에는 총구가 그림과 맞지 않으므로 선은 숨기고 끝점만 남긴다
	var sprinting: bool = _player.visual.has_upper and not _player.visual.is_upper_visible()
	if not sprinting:
		draw_line(muzzle, sight_end, Color(LASER_GLOW, 0.35 if ready else 0.12), LASER_GLOW_WIDTH)
		draw_line(muzzle, sight_end, Color(LASER_CORE, 0.95 if ready else 0.3), LASER_CORE_WIDTH)
	draw_circle(sight_end, 3.5, Color(LASER_GLOW, 0.45 if ready else 0.15))
	draw_circle(sight_end, 1.5, Color(LASER_CORE, 0.95 if ready else 0.3))
	# 예광탄
	for tracer in _tracers:
		var alpha := clampf(float(tracer["t"]) / tracer_time, 0.0, 1.0)
		draw_line(tracer["from"], tracer["to"], Color(TRACER_COLOR, alpha), 3.0 * alpha + 1.0)
	# 관통 미리보기: 이번에 쏘면 맞을 적 머리 위 X 표식
	for enemy in sight_targets:
		if is_instance_valid(enemy) and not enemy.is_dead():
			var head := enemy.global_position + Vector2(0.0, -enemy.half_size.y - 10.0)
			draw_line(head + Vector2(-4, -4), head + Vector2(4, 4), RETICLE_ENEMY, 2.0)
			draw_line(head + Vector2(-4, 4), head + Vector2(4, -4), RETICLE_ENEMY, 2.0)
	# 레티클 + 장전 진행 호
	var color := RETICLE_ENEMY if sight_kind == &"enemy" else RETICLE_DEFAULT
	draw_arc(aim_point, 8.0, 0.0, TAU, 24, Color(color, 0.9), 1.5)
	draw_line(aim_point + Vector2(-14, 0), aim_point + Vector2(-4, 0), color, 1.5)
	draw_line(aim_point + Vector2(4, 0), aim_point + Vector2(14, 0), color, 1.5)
	draw_line(aim_point + Vector2(0, -14), aim_point + Vector2(0, -4), color, 1.5)
	draw_line(aim_point + Vector2(0, 4), aim_point + Vector2(0, 14), color, 1.5)
	if cooldown_left > 0.0:
		var progress := 1.0 - cooldown_left / maxf(cooldown, 0.001)
		draw_arc(aim_point, 12.0, -PI * 0.5, -PI * 0.5 + TAU * progress, 32, Color(1, 1, 1, 0.7), 2.0)
