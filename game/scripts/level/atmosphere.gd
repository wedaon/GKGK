class_name Atmosphere
extends Node2D
## 화면 맨 앞(게임 화면과 HUD 사이)의 공기: 가장자리가 어둑한 비네트, 카메라보다 빨리 흘러가는 앞쪽 안개,
## 바람에 날리는 피안화 꽃잎과 위로 떠오르는 넋 조각. 모두 옅게 깔아 게임 화면을 가리지 않는다.
## CanvasLayer(게임 화면보다 위, HUD 보다 아래) 아래에 둔다. 화면 좌표로 그린다.

const PETAL := Color("d42a3c")
const PETAL_LIGHT := Color("f05a64")
const SOUL := Color(0.7, 0.95, 1.0)
const FOG := Color(0.55, 0.78, 1.0)

@export var camera_path: NodePath
## 비네트 세기 (0 이면 끔)
@export_range(0.0, 1.0) var vignette_strength: float = 0.55
@export var fog_alpha: float = 0.05

var _camera: Camera2D
var _t := 0.0
var _petals := PackedVector4Array()  # x(0~1), y(0~1), speed, phase
var _motes := PackedVector4Array()
var _vignette: ColorRect

const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform float strength = 0.55;
uniform vec4 tint : source_color = vec4(0.02, 0.03, 0.10, 1.0);
void fragment() {
	vec2 d = (UV - 0.5) * vec2(1.6, 1.0);
	float v = smoothstep(0.42, 0.95, length(d));
	COLOR = vec4(tint.rgb, v * strength);
}
"""


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # 부드러운 빛 그림은 매끈하게
	_camera = get_node_or_null(camera_path) as Camera2D
	var rng := RandomNumberGenerator.new()
	rng.seed = 7707
	for i in 16:
		_petals.append(Vector4(rng.randf(), rng.randf(), 0.6 + rng.randf() * 0.8, rng.randf() * TAU))
	for i in 18:
		_motes.append(Vector4(rng.randf(), rng.randf(), 0.4 + rng.randf() * 0.6, rng.randf() * TAU))
	_vignette = ColorRect.new()
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	var shader := Shader.new()
	shader.code = VIGNETTE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter(&"strength", vignette_strength)
	_vignette.material = mat
	_vignette.show_behind_parent = true
	add_child(_vignette)


func _process(delta: float) -> void:
	_t += delta
	var size := get_viewport_rect().size
	_vignette.size = size
	_vignette.visible = vignette_strength > 0.0
	queue_redraw()


func _draw() -> void:
	var size := get_viewport_rect().size
	var cam := _camera.get_screen_center_position() if _camera != null else Vector2.ZERO
	# 앞쪽 안개: 화면 아래쪽과 가운데 높이에 큰 덩어리가 카메라보다 빠르게 지나간다
	for k in 6:
		var depth := 1.15 + k * 0.05
		var x := fposmod(k * 310.0 - cam.x * depth + _t * 14.0, size.x + 500.0) - 250.0
		var y := size.y * (0.92 if k % 2 == 0 else 0.6) + sin(_t * 0.3 + k) * 12.0 - cam.y * 0.05
		LevelProps.soft_blob(self, Vector2(x, y), Vector2(260.0 + k * 24.0, 80.0 + k * 6.0), Color(FOG, fog_alpha))
	# 피안화 꽃잎: 비스듬히 날리며 팔랑인다
	for p in _petals:
		var fall := fposmod(p.y + _t * 0.035 * p.z, 1.0)
		var x := fposmod(p.x * (size.x + 200.0) + _t * 40.0 * p.z - cam.x * 1.1, size.x + 200.0) - 100.0
		var y := fall * (size.y + 60.0) - 30.0
		var flutter := sin(_t * 3.0 * p.z + p.w)
		x += sin(_t * 1.1 + p.w) * 18.0
		var w := 4.0 * absf(flutter) + 1.0
		draw_rect(Rect2(roundf(x), roundf(y), roundf(w), 3.0), Color(PETAL if flutter > 0.0 else PETAL_LIGHT, 0.55))
	# 위로 떠오르는 넋 조각
	for m in _motes:
		var rise := fposmod(m.y - _t * 0.025 * m.z, 1.0)
		var x := fposmod(m.x * (size.x + 100.0) - cam.x * 1.05, size.x + 100.0) - 50.0 + sin(_t * 0.9 + m.w) * 10.0
		var y := rise * size.y
		var a := sin(rise * PI) * (0.5 + 0.5 * sin(_t * 2.0 + m.w))
		LevelProps.soft_blob(self, Vector2(x, y) + Vector2(1.5, 1.5), Vector2(8.0, 8.0), Color(SOUL, 0.18 * a))
		draw_rect(Rect2(roundf(x), roundf(y), 3.0, 3.0), Color(SOUL, 0.55 * a))
