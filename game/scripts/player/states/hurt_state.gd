extends PlayerState
## HURT: 피격 경직. 맞은 반대 방향으로 넉백되고 stun_time 동안 조작할 수 없다.
## 무적 시간(깜빡임)은 Player.invulnerable_timer 가 따로 관리하므로 경직이 끝나도 잠시 무적이 남는다.

@export var stun_time: float = 0.25
## 넉백 속도 (x 는 수평 크기, y 는 위로 튀는 속도)
@export var knockback: Vector2 = Vector2(240.0, -220.0)
@export var friction: float = 600.0


func get_allowed_transitions() -> Array[StringName]:
	return [&"Idle", &"Run", &"Jump", &"Fall"]


func enter(_previous: StringName, msg: Dictionary) -> void:
	var direction: Vector2 = msg.get("direction", Vector2.ZERO)
	var side := signf(direction.x)
	if side == 0.0:
		side = -float(player.facing)
	player.velocity = Vector2(side * knockback.x, knockback.y)
	player.from_jump = false
	player.jump_buffer_timer = 0.0


func physics_update(delta: float) -> void:
	if state_machine.time_in_state >= stun_time:
		transition(player.get_locomotion_state_name())
		return
	player.velocity.x = move_toward(player.velocity.x, 0.0, friction * delta)
	player.apply_gravity(delta)
