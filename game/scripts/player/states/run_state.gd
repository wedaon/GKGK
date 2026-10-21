extends PlayerState
## RUN: 지상 이동. 입력도 없고 거의 멈추면 IDLE, 발판을 벗어나면 FALL(코요테 타이머 가동).


func get_allowed_transitions() -> Array[StringName]:
	return [&"Idle", &"Jump", &"Fall"]


func physics_update(delta: float) -> void:
	if try_ground_jump():
		return
	if not player.is_on_floor():
		transition(&"Fall")
		return
	if not player.is_moving_on_ground():
		transition(&"Idle")
		return
	player.apply_horizontal(delta, false)
	player.apply_gravity(delta)
