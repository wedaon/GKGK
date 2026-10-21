extends Node
## 히트스톱(타격 정지): 아주 짧은 시간 Engine.time_scale 을 낮춰 타격감을 만든다.
## 지속 시간은 time_scale 을 무시하는 SceneTreeTimer(배율 미적용 게임 시간)로 잰다.
## → 벽시계 기준과 달리 녹화(--write-movie)/고정 FPS 실행에서도 결정적으로 같은 길이가 된다.
## 겹쳐서 발동하면 가장 강한 배율을 쓰고, 모든 히트스톱이 끝난 뒤에만 원래 배율로 복구한다.

var _active: int = 0
var _base_scale: float = 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## duration 초(배율 미적용 시간) 동안 시간 배율을 time_scale 로 낮춘다. 호출 측은 await 하지 않아도 된다.
func trigger(duration: float = 0.06, time_scale: float = 0.05) -> void:
	if duration <= 0.0 or not is_finite(duration):
		return
	if _active == 0:
		_base_scale = Engine.time_scale
	_active += 1
	Engine.time_scale = minf(Engine.time_scale, clampf(time_scale, 0.0, 1.0))
	# process_always=true, process_in_physics=false, ignore_time_scale=true
	await get_tree().create_timer(duration, true, false, true).timeout
	_active -= 1
	if _active <= 0:
		_active = 0
		Engine.time_scale = _base_scale


func is_active() -> bool:
	return _active > 0
