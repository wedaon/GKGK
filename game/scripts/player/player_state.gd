class_name PlayerState
extends State
## 플레이어 전용 상태 기반 클래스: 타입이 지정된 player 참조와 공용 헬퍼를 제공한다.

var player: Player


func setup(actor: Node) -> void:
	player = actor as Player
	assert(player != null, "PlayerState 는 Player 소유자가 필요합니다.")


## 버퍼된 점프 + (지상 또는 코요테) 이면 점프 상태로 전이한다.
func try_ground_jump() -> bool:
	if player.has_buffered_jump() and player.can_ground_jump():
		return transition(&"Jump", {"jump": true})
	return false
