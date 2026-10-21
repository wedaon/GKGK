class_name GroundShadow
extends Node2D
## 발밑 그림자: 부모(캐릭터) 바로 아래 바닥에 반투명 검은 타원을 그린다 — 떠 있는 느낌을 없앤다.
## 공중에 뜨면 그림자는 아래 바닥에 남고, 높이 올라갈수록 작고 옅어진다.

## 부모 중심에서 발까지의 거리 (플레이어 충돌체 30px 의 절반)
@export var feet_offset: float = 15.0
## 이 높이보다 위에서는 그림자를 그리지 않는다
@export var max_height: float = 240.0
## 땅에 서 있을 때의 타원 반지름
@export var radius: Vector2 = Vector2(12, 3.5)
@export var color: Color = Color(0, 0, 0, 0.4)
## 바닥 레이어 (world)
@export_flags_2d_physics var floor_mask: int = 1

var _ground_y := 0.0
var _height := INF


func _physics_process(_delta: float) -> void:
	var owner_node := get_parent() as Node2D
	var feet := owner_node.global_position + Vector2(0, feet_offset)
	var query := PhysicsRayQueryParameters2D.create(feet + Vector2(0, -2), feet + Vector2(0, max_height), floor_mask)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		_height = INF
	else:
		_ground_y = hit["position"].y
		_height = maxf(0.0, _ground_y - feet.y)
	queue_redraw()


func _draw() -> void:
	if _height == INF:
		return
	var t := clampf(1.0 - _height / max_height, 0.0, 1.0)
	var size := radius * (0.45 + 0.55 * t)
	draw_set_transform(Vector2(0, _ground_y - global_position.y), 0.0, size)
	draw_circle(Vector2.ZERO, 1.0, Color(color, color.a * t))
	draw_set_transform(Vector2.ZERO)
