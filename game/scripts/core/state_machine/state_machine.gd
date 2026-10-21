class_name StateMachine
extends Node
## 범용 유한 상태 기계 (상태 패턴).
## - 자식 State 노드를 자동 수집하고, 노드 이름으로 상태를 식별한다.
## - 스스로 _physics_process 를 돌리지 않는다. 소유자(Player 등)가 physics_update() /
##   post_physics_update() 를 호출해 "입력 → 상태 → 이동 → 이동 후 처리" 순서를 명시적으로 보장한다.
## - 안전장치: 미등록/비허용 전이 거부, enter/exit 안에서의 재귀 전이 거부,
##   프레임당 전이 횟수 제한(상태 핑퐁으로 인한 무한 루프·멈춤 방지).

signal state_changed(from: StringName, to: StringName)
signal transition_rejected(from: StringName, to: StringName, reason: String)

## 시작 상태 (비우면 첫 번째 자식 State)
@export var initial_state: State
## 한 프레임에 허용하는 최대 전이 횟수
@export_range(1, 16) var max_transitions_per_frame: int = 4
## 거부된 전이를 경고로 출력할지 여부 (개발 중 버그 탐지용)
@export var warn_on_reject: bool = true

## 현재 상태 노드
var current: State
## 직전 상태 이름
var previous_name: StringName = &""
## 현재 상태에 머문 시간 (초)
var time_in_state: float = 0.0

var _states: Dictionary = {}  # StringName -> State
var _transitioning: bool = false
var _transitions_this_frame: int = 0


## 상태들을 수집하고 시작 상태로 진입한다. 소유자의 _ready 마지막에 호출할 것
## (그래야 상태의 enter() 가 소유자의 @onready 변수를 안전하게 참조할 수 있다).
func start(actor: Node, initial: StringName = &"") -> void:
	_states.clear()
	for child in get_children():
		if child is State:
			var state := child as State
			_states[state.name] = state
			state.state_machine = self
			state.setup(actor)
	assert(not _states.is_empty(), "StateMachine 에 State 자식 노드가 없습니다.")

	var start_name := initial
	if start_name == &"":
		start_name = initial_state.name if initial_state != null else (_states.keys()[0] as StringName)
	assert(_states.has(start_name), "알 수 없는 시작 상태: %s" % start_name)

	current = _states[start_name]
	previous_name = &""
	time_in_state = 0.0
	current.enter(&"", {})
	state_changed.emit(&"", start_name)


func has_state(state_name: StringName) -> bool:
	return _states.has(state_name)


func get_state(state_name: StringName) -> State:
	return _states.get(state_name) as State


func current_name() -> StringName:
	return current.name if current != null else &""


func is_in(state_name: StringName) -> bool:
	return current != null and current.name == state_name


## 일반 전이: 등록 여부, 허용 목록, 재귀, 프레임당 횟수를 모두 검사한다.
func transition_to(target: StringName, msg: Dictionary = {}) -> bool:
	var from := current_name()
	if current == null:
		return _reject(from, target, "상태 기계가 시작되지 않음")
	if _transitioning:
		return _reject(from, target, "enter/exit 내부의 재귀 전이")
	if not _states.has(target):
		return _reject(from, target, "등록되지 않은 상태")
	if not current.can_transition_to(target):
		return _reject(from, target, "허용되지 않은 전이")
	if _transitions_this_frame >= max_transitions_per_frame:
		return _reject(from, target, "프레임당 전이 한도 초과 (상태 핑퐁 의심)")
	_transitions_this_frame += 1
	_switch(target, msg)
	return true


## 강제 전이: 허용 목록과 프레임 한도를 무시한다. 리스폰/오류 복구 전용.
func force_transition(target: StringName, msg: Dictionary = {}) -> void:
	assert(_states.has(target), "등록되지 않은 상태로 강제 전이: %s" % target)
	if _transitioning or not _states.has(target):
		return
	_switch(target, msg)


## 이동 전 단계. 전이가 일어나면 새 상태도 같은 프레임에 즉시 실행한다(입력 지연 0프레임).
func physics_update(delta: float) -> void:
	if current == null:
		return
	_transitions_this_frame = 0
	var runs := 0
	while true:
		var before := current
		before.physics_update(delta)
		runs += 1
		if current == before or runs > max_transitions_per_frame:
			break
	time_in_state += delta


## 이동 후 단계
func post_physics_update(delta: float) -> void:
	if current != null:
		current.post_physics_update(delta)


func _switch(target: StringName, msg: Dictionary) -> void:
	var from := current_name()
	_transitioning = true
	if current != null:
		current.exit(target)
	previous_name = from
	current = _states[target]
	time_in_state = 0.0
	current.enter(from, msg)
	_transitioning = false
	state_changed.emit(from, target)


func _reject(from: StringName, to: StringName, reason: String) -> bool:
	if warn_on_reject:
		push_warning("[StateMachine] 전이 거부 %s -> %s : %s" % [from, to, reason])
	transition_rejected.emit(from, to, reason)
	return false
