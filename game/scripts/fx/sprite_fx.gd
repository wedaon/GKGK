class_name SpriteFx
extends Node2D
## 그림 이펙트 한 덩어리 (assets/vfx/, Kenney CC0 — CREDITS.md): 그림 한 장이 커지며 옅어지고 흘러간다
## (총구 섬광·연기·먼지·처치 순간 섬광). 게임 픽셀 크기로 줄인 그림이라 가장 가까운 점 필터로 또렷하게 그린다.
## 히트스톱(시간 정지) 동안은 같이 멈춘다 — 멈춘 순간이 가장 밝은 첫 모습.

const DIR := "res://assets/vfx/"

static var _cache := {}

var texture: Texture2D
var life: float = 0.5
var tint: Color = Color.WHITE
## 처음·끝 배율 (그림 1점 = 배율 px), 처음 투명도, 흘러가는 속도(px/초), 도는 속도(rad/초)
var scale_from: float = 1.0
var scale_to: float = 1.0
var alpha_from: float = 1.0
var velocity: Vector2 = Vector2.ZERO
var spin: float = 0.0
var _t: float = 0.0


static func tex(file: String) -> Texture2D:
	if not _cache.has(file):
		_cache[file] = load(DIR + file) as Texture2D
	return _cache[file]


## 이펙트 하나 (parent 의 자식으로, 전역 위치 at). additive 면 더하기 섞기로 번쩍인다.
static func puff(parent: Node, file: String, at: Vector2, seconds: float, from_scale: float, to_scale: float,
		color: Color = Color.WHITE, drift: Vector2 = Vector2.ZERO, additive: bool = false) -> SpriteFx:
	var fx := SpriteFx.new()
	fx.texture = tex(file)
	fx.life = seconds
	fx.scale_from = from_scale
	fx.scale_to = to_scale
	fx.alpha_from = color.a
	fx.tint = Color(color, 1.0)
	fx.velocity = drift
	fx.spin = randf_range(-1.5, 1.5)
	fx.rotation = randf() * TAU
	fx.scale = Vector2.ONE * from_scale
	fx.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if additive:
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		fx.material = add
	parent.add_child(fx)
	fx.global_position = at
	return fx


func _process(delta: float) -> void:
	_t += delta
	if _t >= life:
		queue_free()
		return
	var k := _t / life
	scale = Vector2.ONE * lerpf(scale_from, scale_to, 1.0 - pow(1.0 - k, 2.0))
	position += velocity * delta
	velocity *= exp(-delta * 3.0)
	rotation += spin * delta
	queue_redraw()


func _draw() -> void:
	if texture == null:
		return
	var k := _t / life
	var size := texture.get_size()
	draw_texture_rect(texture, Rect2(-size * 0.5, size), false, Color(tint, alpha_from * (1.0 - k) * (1.0 - k)))
