class_name Enemy
extends CharacterBody2D
## 근접 적: 순찰 → (시야에 들어오면) 추격 → 예비 동작(텔레그래프) → 공격 판정 → 후딜 → 반복.
## 공격은 예비 동작으로 미리 읽을 수 있게 한다. 저격 한 발에 사망.
## 사망해도 노드는 남겨 두고 reset() 으로 되살린다 (플레이어 사망 시 방 전체 리셋).

signal died(enemy: Enemy)

enum EnemyState { PATROL, CHASE, WINDUP, ATTACK, RECOVER, DEAD }

## 기본(초롱 요괴) 충돌체 반 크기. 종류마다 실제 크기는 half_size (EnemyKinds 표)
const HALF_SIZE := Vector2(11, 15)
## 스프라이트 규격: assets/sprites/enemy/<이름>.png (48px 가로 스트립, 오른쪽을 봄)
const ANIMATIONS := {
	&"idle": {"fps": 8.0, "loop": true},
	&"walk": {"fps": 10.0, "loop": true},
	&"attack": {"fps": 14.0, "loop": false},
	&"death": {"fps": 10.0, "loop": false},
}
const COLOR_NORMAL := Color(0.86, 0.22, 0.3)
const COLOR_WINDUP := Color(1.0, 0.6, 0.15)
const COLOR_ATTACK := Color(1.0, 0.95, 0.9)

@export var patrol_speed: float = 60.0
@export var chase_speed: float = 125.0
@export var detect_range: float = 300.0
## 시야를 잃는 거리 (감지 거리보다 길게 → 경계에서 상태가 깜빡이지 않게)
@export var lose_range: float = 400.0
## 이 수평 거리 안에 들어오면 공격 예비 동작 시작
@export var attack_range: float = 40.0
## 예비 동작(텔레그래프) 시간: 플레이어가 반응할 수 있는 시간
@export var windup_time: float = 0.4
@export var attack_active_time: float = 0.12
@export var recover_time: float = 0.5
## 몸 앞쪽 공격 판정 사각형 크기
@export var attack_size: Vector2 = Vector2(36, 30)
## 공격 1회 피해량 (플레이어 HP 10 기준)
@export var attack_damage: int = 1
@export var gravity: float = 1400.0
@export var max_fall_speed: float = 900.0
@export_range(-1, 1, 2) var start_direction: int = -1
## 적 종류 (EnemyKinds 표의 이름): 모습·충돌체 크기만 다르고 움직임 규칙은 같다
@export var kind: StringName = &"lantern"
## 예비 동작/공격 판정 범위를 화면에 표시 (공격을 읽기 쉽게)
@export var show_attack_area: bool = true
## 플레이어를 발견했을 때 머리 위 '!' 표시 시간
@export var alert_duration: float = 0.6

@onready var visual: CharacterVisual = $Visual

var state: EnemyState = EnemyState.PATROL
## 이 적의 충돌체 반 크기 (종류에 따라)
var half_size: Vector2 = HALF_SIZE
var spawn_position: Vector2 = Vector2.ZERO
var state_time: float = 0.0
## 남은 '!' 표시 시간 (발견 순간 alert_duration 으로 설정)
var alert_time: float = 0.0

var _dir: int = -1
var _player: Player
var _layer: int = 0
var _mask: int = 0
var _death_tween: Tween
var _visual_scale: Vector2 = Vector2.ONE
var _glow: KindGlow


func _ready() -> void:
	add_to_group(&"enemies")
	spawn_position = global_position
	_layer = collision_layer
	_mask = collision_mask
	_dir = -1 if start_direction < 0 else 1
	_apply_kind()
	visual.setup(ANIMATIONS)
	visual.set_fallback_color(COLOR_NORMAL)


## 종류에 맞게 충돌체 크기와 그림(스프라이트 폴더·칸 크기·위치·확대)을 맞춘다
func _apply_kind() -> void:
	if not EnemyKinds.has(kind):
		kind = &"lantern"
	var info := EnemyKinds.info(kind)
	half_size = info["half"]
	var box := RectangleShape2D.new()  # 장면이 같이 쓰는 모양 자원을 건드리지 않도록 새로 만든다
	box.size = half_size * 2.0
	($CollisionShape2D as CollisionShape2D).shape = box
	var folder := EnemyKinds.FOLDER.path_join(String(kind))
	if ResourceLoader.exists(folder.path_join("idle.png")):
		visual.sprite_folder = folder
		visual.frame_size = info["cell"]
		visual.sprite_offset = EnemyKinds.sprite_offset(kind)
		visual.smooth_filter = false
		_visual_scale = Vector2.ONE * EnemyKinds.PIXEL_SCALE
		visual.scale = _visual_scale
	if info.has("glow"):
		_glow = KindGlow.new()
		_glow.color = info["glow"]
		_glow.radius = info["glow_radius"] / _visual_scale.x
		_glow.base = EnemyKinds.art_to_local(kind, info["glow_at"]) / _visual_scale.x
		_glow.position = _glow.base
		visual.add_child(_glow)


func _physics_process(delta: float) -> void:
	if state == EnemyState.DEAD:
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Player
	state_time += delta
	alert_time = maxf(0.0, alert_time - delta)
	velocity.y = minf(velocity.y + gravity * delta, max_fall_speed)
	match state:
		EnemyState.PATROL:
			_patrol()
		EnemyState.CHASE:
			_chase()
		EnemyState.WINDUP:
			velocity.x = 0.0
			if state_time >= windup_time:
				_set_state(EnemyState.ATTACK)
		EnemyState.ATTACK:
			velocity.x = 0.0
			_apply_attack_hit()
			if state_time >= attack_active_time:
				_set_state(EnemyState.RECOVER)
		EnemyState.RECOVER:
			velocity.x = 0.0
			if state_time >= recover_time:
				_set_state(EnemyState.CHASE if _can_see_player(lose_range) else EnemyState.PATROL)
	move_and_slide()
	_update_visual()


func _patrol() -> void:
	if is_on_floor() and (_wall_ahead() or not _floor_ahead()):
		_dir = -_dir
	velocity.x = float(_dir) * patrol_speed
	if _can_see_player(detect_range):
		_set_state(EnemyState.CHASE)
		alert_time = alert_duration  # 발견! 머리 위 '!'


func _chase() -> void:
	if not _can_see_player(lose_range):
		_set_state(EnemyState.PATROL)
		return
	var to_player := _player.global_position - global_position
	if absf(to_player.x) > 2.0:
		_dir = 1 if to_player.x > 0.0 else -1
	if absf(to_player.x) <= attack_range and absf(to_player.y) < 40.0:
		velocity.x = 0.0
		_set_state(EnemyState.WINDUP)
		return
	if is_on_floor() and (_wall_ahead() or not _floor_ahead()):
		velocity.x = 0.0  # 낭떠러지/벽 앞에서는 멈춰서 기다린다
	else:
		velocity.x = float(_dir) * chase_speed


func _set_state(next: EnemyState) -> void:
	state = next
	state_time = 0.0
	if next == EnemyState.WINDUP:
		GameEvents.enemy_telegraph.emit(global_position)
	elif next == EnemyState.ATTACK:
		GameEvents.enemy_attacked.emit(global_position)


## 시야 판정: 거리 + (순찰 중이면) 바라보는 방향 + 벽에 가리지 않음
func _can_see_player(max_distance: float) -> bool:
	if not is_instance_valid(_player) or _player.is_dead():
		return false
	var to_player := _player.global_position - global_position
	if to_player.length() > max_distance:
		return false
	if state == EnemyState.PATROL and signf(to_player.x) != float(_dir) and to_player.length() > 48.0:
		return false
	return _ray(global_position, _player.global_position, 1).is_empty()


func attack_rect() -> Rect2:
	var center := global_position + Vector2(float(_dir) * (half_size.x + attack_size.x * 0.5), 0.0)
	return Rect2(center - attack_size * 0.5, attack_size)


func _apply_attack_hit() -> void:
	if not is_instance_valid(_player) or _player.is_dead():
		return
	if attack_rect().intersects(_player.get_hurtbox_rect()):
		_player.take_damage(attack_damage, Vector2(float(_dir), -0.4))  # 무적 중이면 무시됨 → 한 번의 공격에 한 번만 맞음


func _floor_ahead() -> bool:
	var from := global_position + Vector2(float(_dir) * (half_size.x + 4.0), 0.0)
	return not _ray(from, from + Vector2(0.0, half_size.y + 10.0), 1).is_empty()


func _wall_ahead() -> bool:
	return not _ray(global_position, global_position + Vector2(float(_dir) * (half_size.x + 3.0), 0.0), 1).is_empty()


func _ray(from: Vector2, to: Vector2, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(from, to, mask, [get_rid()])
	return get_world_2d().direct_space_state.intersect_ray(query)


func is_dead() -> bool:
	return state == EnemyState.DEAD


## 저격 명중: 즉시 사망. 시체는 잠시 남았다가 사라진다(노드는 reset 을 위해 유지).
func take_hit(direction: Vector2) -> void:
	if state == EnemyState.DEAD:
		return
	_set_state(EnemyState.DEAD)
	velocity = Vector2.ZERO
	# 물리 콜백 도중 충돌 설정 변경은 지연 적용이 안전하다
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	died.emit(self)
	GameEvents.enemy_killed.emit(self, global_position)
	queue_redraw()
	_death_tween = create_tween()
	if visual.has_animation(&"death"):
		visual.play(&"death", true)
		_death_tween.tween_interval(0.6)
		_death_tween.tween_property(visual, "modulate:a", 0.0, 0.4)
	else:
		visual.set_fallback_color(Color.WHITE)
		_death_tween.set_parallel(true)
		_death_tween.tween_property(self, "position", position + direction.normalized() * 14.0, 0.18)
		_death_tween.tween_property(visual, "scale", Vector2(1.8, 0.15), 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		_death_tween.tween_property(visual, "modulate:a", 0.0, 0.25)


## 시작 상태로 되살린다 (플레이어 리스폰 시 레벨이 호출).
func reset() -> void:
	if _death_tween != null and _death_tween.is_valid():
		_death_tween.kill()
	global_position = spawn_position
	velocity = Vector2.ZERO
	_dir = -1 if start_direction < 0 else 1
	_set_state(EnemyState.PATROL)
	alert_time = 0.0
	collision_layer = _layer
	collision_mask = _mask
	visual.scale = _visual_scale
	visual.modulate = Color.WHITE
	visual.set_fallback_color(COLOR_NORMAL)
	if visual.has_animation(&"idle"):
		visual.play(&"idle", true)
	queue_redraw()


func _update_visual() -> void:
	visual.set_facing(_dir)
	if _glow != null:
		_glow.position = Vector2(_glow.base.x * float(_dir), _glow.base.y)
	match state:
		EnemyState.PATROL, EnemyState.CHASE:
			visual.play(&"walk" if absf(velocity.x) > 1.0 else &"idle")
			visual.set_fallback_color(COLOR_NORMAL)
			visual.modulate = Color.WHITE
		EnemyState.WINDUP:
			visual.play(&"attack")  # 공격 애니메이션 앞부분이 예비 동작
			visual.set_fallback_color(COLOR_WINDUP)
			# 예비 동작 중 깜빡임: 스프라이트를 써도 공격 타이밍이 읽히도록
			var pulse := 0.5 + 0.5 * sin(state_time * 40.0)
			visual.modulate = Color(1.0 + 0.6 * pulse, 1.0 + 0.3 * pulse, 1.0)
		EnemyState.ATTACK, EnemyState.RECOVER:
			visual.play(&"attack")
			visual.set_fallback_color(COLOR_ATTACK if state == EnemyState.ATTACK else COLOR_NORMAL)
			visual.modulate = Color.WHITE
	queue_redraw()


func _draw() -> void:
	if state == EnemyState.DEAD:
		return
	if alert_time > 0.0:
		# 발견 표시 '!': 처음에 살짝 튀어 오른다
		var t := 1.0 - alert_time / maxf(alert_duration, 0.001)
		var head := Vector2(0.0, -half_size.y - 18.0 - 6.0 * sin(minf(t * 4.0, 1.0) * PI))
		var red := Color(1.0, 0.2, 0.25)
		draw_rect(Rect2(head + Vector2(-2, -12), Vector2(4, 9)), red)
		draw_rect(Rect2(head + Vector2(-2, 0), Vector2(4, 4)), red)
	if not show_attack_area:
		return
	if state == EnemyState.WINDUP or state == EnemyState.ATTACK:
		var rect := attack_rect()
		rect.position -= global_position  # 로컬 좌표로
		var fill := Color(1.0, 0.6, 0.15, 0.15) if state == EnemyState.WINDUP else Color(1.0, 1.0, 1.0, 0.45)
		draw_rect(rect, fill)
		draw_rect(rect, Color(1.0, 0.6, 0.15, 0.8), false, 1.0)


## 몸에서 새는 빛 (초롱 요괴의 속불, 업화 해골의 불길): 더하기 섞기로 은은하게 일렁인다
class KindGlow:
	extends Node2D
	var color := Color.WHITE
	var radius := 16.0
	var base := Vector2.ZERO
	var _t := 0.0

	func _ready() -> void:
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = add
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		show_behind_parent = true

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var flicker := 0.8 + 0.2 * sin(_t * 9.0) * sin(_t * 5.3)
		LevelProps.soft_blob(self, Vector2.ZERO, Vector2(radius, radius), Color(color, 0.32 * flicker))
		LevelProps.soft_blob(self, Vector2.ZERO, Vector2(radius, radius) * 0.45, Color(color, 0.25 * flicker))
