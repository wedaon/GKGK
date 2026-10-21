extends Control
## 장전 게이지: 화면 아래 가운데의 얇은 막대. 가운데서 양쪽으로 차오르고, 장전이 끝나면 붉게 바뀐다.

@export var player_path: NodePath
@export var bar_size: Vector2 = Vector2(180, 4)
@export var bottom_margin: float = 22.0

const READY := Color(1.0, 0.25, 0.3)
const CHARGING := Color(1.0, 1.0, 1.0, 0.55)
const TRACK := Color(1.0, 1.0, 1.0, 0.12)

var _player: Player


func _ready() -> void:
	_player = get_node_or_null(player_path) as Player
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if not is_instance_valid(_player):
		return
	var rifle := _player.rifle
	var progress := 1.0 - rifle.cooldown_left / maxf(rifle.cooldown, 0.001)
	var origin := Vector2((size.x - bar_size.x) * 0.5, size.y - bottom_margin - bar_size.y)
	draw_rect(Rect2(origin, bar_size), TRACK)
	# 가운데에서 양쪽으로 차오른다
	var fill := bar_size.x * progress
	var color := READY if progress >= 1.0 else CHARGING
	draw_rect(Rect2(origin + Vector2((bar_size.x - fill) * 0.5, 0.0), Vector2(fill, bar_size.y)), color)
