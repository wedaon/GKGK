class_name State
extends Node
## 상태 패턴의 기본 상태. StateMachine 노드의 자식으로 배치한다.
## 노드 이름(예: "Idle")이 곧 상태 이름이며, 전이는 transition(&"이름") 으로 요청한다.
##
## 규약: physics_update() 는 "전이 검사 → (전이했으면 즉시 return) → 행동" 순서로 작성한다.
## 그래야 StateMachine 이 같은 프레임에 새 상태를 바로 실행해도 물리가 두 번 적용되지 않는다.

## StateMachine 이 start() 시 주입
var state_machine: StateMachine


## StateMachine.start() 에서 1회 호출. 하위 클래스는 actor(소유자)를 타입 지정해 보관한다.
func setup(_actor: Node) -> void:
	pass


## 이 상태에서 전이 가능한 상태 이름 목록. 빈 배열이면 모든 상태로 전이 허용.
## 허용 목록을 두면 잘못된 전이(예: 돌진 중 점프)가 조용히 일어나는 버그를 막을 수 있다.
func get_allowed_transitions() -> Array[StringName]:
	return []


func can_transition_to(target: StringName) -> bool:
	var allowed := get_allowed_transitions()
	return allowed.is_empty() or allowed.has(target)


## 상태 진입. previous 는 직전 상태 이름(시작 시 빈 이름), msg 는 전이 시 전달한 데이터.
func enter(_previous: StringName, _msg: Dictionary) -> void:
	pass


## 상태 종료. next 는 다음 상태 이름.
func exit(_next: StringName) -> void:
	pass


## 물리 틱마다 호출 (이동 전): 전이 검사 + 속도 결정
func physics_update(_delta: float) -> void:
	pass


## 물리 틱마다 호출 (move_and_slide 후): 충돌 결과 반영 등
func post_physics_update(_delta: float) -> void:
	pass


## 편의 함수: 상태 전이 요청
func transition(target: StringName, msg: Dictionary = {}) -> bool:
	return state_machine.transition_to(target, msg)
