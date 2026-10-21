extends PlayerState
## IDLE: 지상 정지. 입력이 생기면 RUN, 발판이 사라지면 FALL.


func get_allowed_transitions() -> Array[StringName]:
	return [&"Run", &"Jump", &"Fall"]


func physics_update(delta: float) -> void:
	if try_ground_jump():
		return
	if not player.is_on_floor():
		transition(&"Fall")
		return
	if player.is_moving_on_ground():
		transition(&"Run")
		return
	player.apply_horizontal(delta, false)
	player.apply_gravity(delta)  # 바닥 접촉 유지
