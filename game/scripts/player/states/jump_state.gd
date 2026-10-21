extends PlayerState
## JUMP: 상승 구간. msg {"jump": true} 로 들어오면 점프 임펄스를 준다.
## (외부 요인으로 상승 중일 때도 이 상태를 쓰며, 그때는 임펄스 없이 들어온다.)
## 점프 키를 일찍 떼면 Player.apply_gravity 의 점프 컷이 적용되어 낮게 뛴다.


func get_allowed_transitions() -> Array[StringName]:
	return [&"Fall", &"Idle", &"Run"]


func enter(_previous: StringName, msg: Dictionary) -> void:
	if msg.get("jump", false):
		player.perform_jump()


func physics_update(delta: float) -> void:
	if player.is_on_floor() and player.velocity.y >= 0.0:
		transition(player.get_ground_state_name())
		return
	if player.velocity.y >= 0.0:  # 정점 통과 또는 천장 충돌
		transition(&"Fall")
		return
	player.apply_horizontal(delta, true)
	player.apply_gravity(delta)
