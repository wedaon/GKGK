extends Node
## 기본 입력 매핑을 런타임에 등록한다.
## project.godot 의 장황한 InputEvent 직렬화를 피하고, 텍스트만으로 키 배치를 관리하기 위함.
## 프로젝트 설정(Input Map)에 같은 이름의 액션이 이미 있으면 그쪽을 존중하고 건드리지 않는다.
##
## 물리 키코드(physical_keycode)를 사용하므로 한글 IME 상태/자판 배열과 무관하게 동작한다.

## 이 스크립트가 직접 만든 액션 (사용자 정의 액션에는 이벤트를 덧붙이지 않기 위해 추적)
var _created: Dictionary = {}


func _init() -> void:
	# _init 에서 등록해야 다른 노드들의 _ready 보다 먼저 준비된다.
	_add_keys(&"move_left", [KEY_A, KEY_LEFT])
	_add_keys(&"move_right", [KEY_D, KEY_RIGHT])
	_add_keys(&"jump", [KEY_SPACE, KEY_W, KEY_UP])
	_add_mouse(&"shoot", MOUSE_BUTTON_LEFT)
	_add_keys(&"shoot", [KEY_J])
	_add_keys(&"respawn", [KEY_R])
	_add_keys(&"toggle_debug", [KEY_F1])
	_add_keys(&"pause", [KEY_ESCAPE, KEY_P])


## 액션을 (필요하면) 만들고 이 스크립트가 관리하는 액션일 때만 true 를 돌려준다.
func _ensure_action(action: StringName) -> bool:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
		_created[action] = true
	return _created.has(action)


func _add_keys(action: StringName, keys: Array) -> void:
	if not _ensure_action(action):
		return
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)


func _add_mouse(action: StringName, button: MouseButton) -> void:
	if not _ensure_action(action):
		return
	var event := InputEventMouseButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)
