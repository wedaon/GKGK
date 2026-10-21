extends Control
## HP 표시: 화면 왼쪽 아래에 칸(pip) 단위로 그린다. 피격하면 잠깐 흰색으로 번쩍인다.

@export var player_path: NodePath
@export var pip_size: Vector2 = Vector2(14, 14)
@export var pip_gap: float = 4.0
@export var margin: Vector2 = Vector2(16, 16)

const FULL := Color(0.95, 0.3, 0.38)
const EMPTY := Color(1, 1, 1, 0.15)
const OUTLINE := Color(0, 0, 0, 0.6)

var _player: Player
var _flash: float = 0.0


func _ready() -> void:
	_player = get_node_or_null(player_path) as Player
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameEvents.player_damaged.connect(func(_a: int, _hp: int, _p: Vector2) -> void: _flash = 0.15)


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	queue_redraw()


func _draw() -> void:
	if not is_instance_valid(_player):
		return
	var origin := Vector2(margin.x, size.y - margin.y - pip_size.y)
	for i in _player.max_hp:
		var rect := Rect2(origin + Vector2(i * (pip_size.x + pip_gap), 0.0), pip_size)
		var color := FULL if i < _player.hp else EMPTY
		if _flash > 0.0 and i < _player.hp:
			color = Color.WHITE
		draw_rect(rect, color)
		draw_rect(rect, OUTLINE, false, 1.0)
