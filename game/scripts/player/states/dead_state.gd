extends PlayerState
## DEAD (1HP): 피격 즉시 진입(force_transition). 넉백되며 쓰러지고, respawn_delay 후 체크포인트에서 재시작.
## 리스폰 시 GameEvents.player_respawned 가 발생해 레벨이 적을 되살린다(방 전체 리셋).

@export var respawn_delay: float = 0.8
## 피격 방향의 반대로 밀려나는 속도 (x 는 수평 크기, y 는 위로 튀는 속도)
@export var knockback: Vector2 = Vector2(220.0, -260.0)
@export var ground_friction: float = 900.0


func get_allowed_transitions() -> Array[StringName]:
	return [&"Idle"]


func enter(_previous: StringName, msg: Dictionary) -> void:
	var direction: Vector2 = msg.get("direction", Vector2.ZERO)
	var side := signf(direction.x)
	if side == 0.0:
		side = -float(player.facing)  # 방향 정보가 없으면 바라보는 반대쪽으로 쓰러진다
	player.velocity = Vector2(side * knockback.x, knockback.y)
	player.from_jump = false
	player.jump_buffer_timer = 0.0


func physics_update(delta: float) -> void:
	if state_machine.time_in_state >= respawn_delay:
		player.respawn()
		return
	player.velocity.x = move_toward(player.velocity.x, 0.0, ground_friction * delta)
	player.apply_gravity(delta)
