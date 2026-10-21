extends PlayerState
## FALL: 하강 구간. 코요테 시간 안의 점프와, 착지 직전 버퍼된 점프를 처리한다.


func get_allowed_transitions() -> Array[StringName]:
	return [&"Jump", &"Idle", &"Run"]


func physics_update(delta: float) -> void:
	if try_ground_jump():  # 코요테 점프
		return
	if player.is_on_floor():
		# 착지. 버퍼된 점프가 있으면 같은 프레임에 Idle/Run → Jump 로 이어진다.
		transition(player.get_ground_state_name())
		return
	if player.velocity.y < 0.0:  # 외부 요인으로 다시 상승
		transition(&"Jump")
		return
	player.apply_horizontal(delta, true)
	player.apply_gravity(delta)
