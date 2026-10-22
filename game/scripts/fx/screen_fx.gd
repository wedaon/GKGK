class_name ScreenFx
extends CanvasLayer
## 화면 후처리 충격 (타격감): 처치·여럿 처치·피격 순간 화면 전체에 색 번짐(RGB 갈라짐) · 방사 블러 · 섬광을 짧게 건다.
## 게임 화면(배경·레벨·앞 공기)까지만 덮고 HUD(층 10)는 건드리지 않는다. 쉬는 동안은 꺼 둬서 비용이 없다.
## FxDirector 가 pulse() 를 부른다 (게임 규칙과 분리).

const SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float aberration = 0.0;
uniform float blur = 0.0;
uniform float flash = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0);
uniform vec2 center = vec2(0.5);
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 dir = uv - center;
	vec2 off = dir * aberration * 0.018;
	vec3 col = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		vec2 b = dir * (float(i) / 6.0) * blur * 0.05;
		col.r += texture(screen_tex, uv - b + off).r;
		col.g += texture(screen_tex, uv - b).g;
		col.b += texture(screen_tex, uv - b - off).b;
	}
	col /= 6.0;
	COLOR = vec4(mix(col, flash_color.rgb, flash), 1.0);
}
"""

var _rect: ColorRect
var _mat: ShaderMaterial
## 지금 세기 (매 프레임 줄어든다)
var _aberration := 0.0
var _blur := 0.0
var _flash := 0.0
var _decay := 4.0


func _ready() -> void:
	layer = 8
	process_mode = Node.PROCESS_MODE_ALWAYS  # 히트스톱(시간 정지) 중에도 줄어든다
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_rect.material = _mat
	_rect.visible = false
	add_child(_rect)


## 충격 한 번: 색 번짐·블러·섬광 세기(0~1), 섬광 색, 줄어드는 시간(초), 충격 중심(월드 좌표, 없으면 화면 가운데)
func pulse(aberration: float, blur: float, flash: float, color: Color = Color.WHITE, time: float = 0.25, world: Variant = null) -> void:
	_aberration = maxf(_aberration, aberration)
	_blur = maxf(_blur, blur)
	_flash = maxf(_flash, flash)
	_decay = 1.0 / maxf(time, 0.01)
	_mat.set_shader_parameter(&"flash_color", color)
	var size := get_viewport().get_visible_rect().size
	var center := Vector2(0.5, 0.5)
	if world is Vector2 and size.x > 0.0:
		center = (get_viewport().get_canvas_transform() * (world as Vector2)) / size
	_mat.set_shader_parameter(&"center", center.clamp(Vector2.ZERO, Vector2.ONE))
	_apply()


func is_active() -> bool:
	return _rect.visible


func _process(delta: float) -> void:
	if not _rect.visible:
		return
	# 히트스톱 동안은 배율 미적용 시간으로 줄어든다 (멈춘 순간에 충격이 가장 세게 보인다)
	var step := delta / maxf(Engine.time_scale, 0.0001) if Engine.time_scale < 1.0 else delta
	step = minf(step, 0.05)
	_aberration = maxf(0.0, _aberration - step * _decay)
	_blur = maxf(0.0, _blur - step * _decay * 1.4)
	_flash = maxf(0.0, _flash - step * _decay * 2.5)
	_apply()


func _apply() -> void:
	_mat.set_shader_parameter(&"aberration", _aberration)
	_mat.set_shader_parameter(&"blur", _blur)
	_mat.set_shader_parameter(&"flash", _flash)
	_rect.visible = _aberration > 0.001 or _blur > 0.001 or _flash > 0.001
