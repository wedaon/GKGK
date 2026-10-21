class_name CharacterVisual
extends Node2D
## 캐릭터 표현 계층: 스프라이트 시트가 있으면 AnimatedSprite2D 로, 없으면 자식 "Fallback" 도형으로 보여 준다.
## 스프라이트는 기본으로 오른쪽을 본다고 가정하고, 왼쪽을 볼 때 좌우로 뒤집는다.
## 게임플레이 코드는 play()/set_facing() 만 호출하므로 아트가 바뀌어도 로직은 그대로다.
##
## 상체 층(선택): <sprite_folder>/upper 에도 스트립이 있으면 하체 그림 위에 상체를 따로 그린다.
## 상체는 upper_pivot(골반)을 축으로 돌릴 수 있어서, 다리는 그대로 둔 채 총만 조준 방향을 따라간다.
## 총 층(선택): <sprite_folder>/upper/gun 에 상체 동작과 같은 이름의 스트립이 있으면, 그 동작에서는 총을
## 상체 위에 따로 그린다. 총은 상체와 함께 돌고, gun_pivot(어깨)을 축으로 더 돌릴 수 있다.

@export_dir var sprite_folder: String = ""
@export var frame_size: int = 48
## 스프라이트 중심 위치. 기본값: 48px 프레임의 바닥(발)을 30px 충돌체의 바닥(+15)에 맞춤 → 15 - 24 = -9
@export var sprite_offset: Vector2 = Vector2(0, -9)
## 고해상도 그림을 노드 scale 로 줄여 쓸 때 켠다: 최근접 대신 밉맵 선형 필터 (계단 현상·깜빡임 방지)
@export var smooth_filter: bool = false
## 상체 회전축: 프레임 가운데에서 잰 위치(그림 px). 상체 층이 없으면 쓰지 않는다.
@export var upper_pivot: Vector2 = Vector2.ZERO
## 총 회전축: 프레임 가운데에서 잰 위치(그림 px). 총 층이 없으면 쓰지 않는다.
@export var gun_pivot: Vector2 = Vector2.ZERO
## 상체 그림의 관절을 부드럽게: 허리는 경첩처럼 꺾이지 않고 휘며, 어깨 아래 옷자락이 총을 따라간다 (upper_bend.gdshader)
@export var soft_joints: bool = false

const UPPER_BEND_SHADER := preload("res://scripts/visual/upper_bend.gdshader")

var has_sprites: bool = false
var has_upper: bool = false
var has_gun: bool = false
## 하체 층 (상체 층이 없으면 캐릭터 전체)
var sprite: AnimatedSprite2D
var upper_sprite: AnimatedSprite2D
var gun_sprite: AnimatedSprite2D
var facing: int = 1

## 두 층을 함께 좌우로 뒤집는 부모
var _flip: Node2D
var _upper_root: Node2D
var _gun_root: Node2D
var _upper_shift: Vector2 = Vector2.ZERO
var _bend: ShaderMaterial

@onready var _fallback: Node2D = get_node_or_null("Fallback") as Node2D


## specs: 하체(또는 전체) 애니메이션, upper_specs: 상체 애니메이션 (비우면 상체 층 없음).
## 총 층은 upper_specs 의 이름 가운데 upper/gun 폴더에 파일이 있는 것만 생긴다.
func setup(specs: Dictionary, upper_specs: Dictionary = {}) -> void:
	if sprite_folder == "":
		return
	var frames := SpriteSheetLoader.build(sprite_folder, specs, frame_size)
	has_sprites = not frames.get_animation_names().is_empty()
	if not has_sprites:
		return
	_flip = Node2D.new()
	add_child(_flip)
	sprite = _make_sprite(frames)
	sprite.position = sprite_offset
	_flip.add_child(sprite)
	if not upper_specs.is_empty():
		var upper_folder := sprite_folder.path_join("upper")
		var upper_frames := SpriteSheetLoader.build(upper_folder, upper_specs, frame_size)
		has_upper = not upper_frames.get_animation_names().is_empty()
		if has_upper:
			_upper_root = Node2D.new()
			_upper_root.position = sprite_offset + upper_pivot
			_flip.add_child(_upper_root)
			upper_sprite = _make_sprite(upper_frames)
			upper_sprite.position = -upper_pivot
			_upper_root.add_child(upper_sprite)
			if soft_joints:
				_bend = ShaderMaterial.new()
				_bend.shader = UPPER_BEND_SHADER
				_bend.set_shader_parameter(&"cell", float(frame_size))
				_bend.set_shader_parameter(&"hip", Vector2.ONE * frame_size * 0.5 + upper_pivot)
				upper_sprite.material = _bend
			var gun_frames := SpriteSheetLoader.build(upper_folder.path_join("gun"), upper_specs, frame_size)
			has_gun = not gun_frames.get_animation_names().is_empty()
			if has_gun:
				_gun_root = Node2D.new()
				_gun_root.position = gun_pivot - upper_pivot
				_upper_root.add_child(_gun_root)
				gun_sprite = _make_sprite(gun_frames)
				gun_sprite.position = -gun_pivot
				gun_sprite.visible = false
				_gun_root.add_child(gun_sprite)
	if _fallback != null:
		_fallback.visible = false


## 부드러운 관절 셰이더에 지금 자세를 알려 준다 (그리는 프레임마다: 애니메이션 프레임이 여기서 바뀌므로)
func _process(_delta: float) -> void:
	if _bend == null:
		return
	var frame := upper_sprite.sprite_frames.get_frame_texture(upper_sprite.animation, upper_sprite.frame) as AtlasTexture
	if frame != null:
		var size := frame.atlas.get_size()
		_bend.set_shader_parameter(&"frame_rect", Vector4(frame.region.position.x / size.x, frame.region.position.y / size.y,
				frame.region.size.x / size.x, frame.region.size.y / size.y))
	_bend.set_shader_parameter(&"shoulder", Vector2.ONE * frame_size * 0.5 + gun_pivot)
	_bend.set_shader_parameter(&"body_tilt", get_upper_tilt())
	_bend.set_shader_parameter(&"gun_tilt", get_gun_tilt())


func _make_sprite(frames: SpriteFrames) -> AnimatedSprite2D:
	var node := AnimatedSprite2D.new()
	node.sprite_frames = frames
	# 픽셀아트는 보간 없이 선명하게, 줄여 쓰는 고해상도 그림은 밉맵으로 부드럽게
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if smooth_filter else CanvasItem.TEXTURE_FILTER_NEAREST
	return node


func has_animation(anim: StringName) -> bool:
	return has_sprites and sprite.sprite_frames.has_animation(anim)


func has_upper_animation(anim: StringName) -> bool:
	return has_upper and upper_sprite.sprite_frames.has_animation(anim)


## 지금 총을 따로 그리고 있는지 (재생 중인 상체 동작에 총 층 그림이 있을 때)
func is_gun_separate() -> bool:
	return has_gun and gun_sprite.visible


## anim 을 재생한다. 없는 애니메이션이면 idle(없으면 첫 애니메이션)로 대체. 반복 안 함 애니메이션은 마지막 프레임에서 멈춘다.
func play(anim: StringName, restart: bool = false) -> void:
	if has_sprites:
		_play_on(sprite, anim, &"idle", restart)


## 상체 층의 anim 을 재생한다. 없는 애니메이션이면 aim(없으면 첫 애니메이션)으로 대체.
## 같은 이름의 총 층 그림이 있으면 함께 재생하고, 없으면 총 층을 숨긴다(총이 상체 그림에 들어 있는 동작).
func play_upper(anim: StringName, restart: bool = false) -> void:
	if not has_upper:
		return
	_play_on(upper_sprite, anim, &"aim", restart)
	if has_gun:
		var playing := upper_sprite.animation
		gun_sprite.visible = gun_sprite.sprite_frames.has_animation(playing)
		if gun_sprite.visible:
			_play_on(gun_sprite, playing, playing, restart)


func _play_on(target: AnimatedSprite2D, anim: StringName, fallback: StringName, restart: bool) -> void:
	var frames := target.sprite_frames
	var chosen := anim
	if not frames.has_animation(chosen):
		chosen = fallback if frames.has_animation(fallback) else frames.get_animation_names()[0]
	if restart or target.animation != chosen:
		target.play(chosen)
		target.set_frame_and_progress(0, 0.0)


## 상체를 회전축 기준으로 돌린다 (라디안, 오른쪽을 볼 때 기준: 음수 = 총구가 위로).
func set_upper_tilt(radians: float) -> void:
	if has_upper:
		_upper_root.rotation = radians


func get_upper_tilt() -> float:
	return _upper_root.rotation if has_upper else 0.0


## 상체(와 총)를 통째로 옮긴다 (그림 px). 달릴 때 걸음에 맞춰 들썩이는 등, 하체 동작에 상체를 맞출 때 쓴다.
## 상체·총 층을 보이거나 숨긴다 (하체 그림 하나에 온몸이 다 들어 있는 동작, 예: 질주)
func set_upper_visible(on: bool) -> void:
	if has_upper:
		_upper_root.visible = on


func is_upper_visible() -> bool:
	return has_upper and _upper_root.visible


func set_upper_shift(shift: Vector2) -> void:
	_upper_shift = shift
	if has_upper:
		_upper_root.position = sprite_offset + upper_pivot + shift


## 총 회전축을 바꾼다 (자세 그림마다 어깨 위치가 다르다). 프레임 가운데에서 잰 위치(그림 px).
func set_gun_pivot(pivot: Vector2) -> void:
	gun_pivot = pivot
	if has_gun:
		_gun_root.position = gun_pivot - upper_pivot
		gun_sprite.position = -gun_pivot


## 총을 어깨 기준으로 상체보다 더 돌린다 (라디안, 음수 = 총구가 위로). 총을 따로 그리는 동작에서만 보인다.
func set_gun_tilt(radians: float) -> void:
	if has_gun:
		_gun_root.rotation = radians


## 총이 상체보다 더 돌아가 있는 각도. 총을 따로 그리고 있지 않으면 0.
func get_gun_tilt() -> float:
	return _gun_root.rotation if is_gun_separate() else 0.0


## 상체에 붙어 있는 점(총구 등)의 현재 위치. offset 은 이 노드의 부모 기준 좌표로,
## 오른쪽을 보고 상체를 돌리지 않았을 때의 위치다. 총·상체 회전과 좌우 뒤집기를 반영해 돌려준다.
func aimed_offset(offset: Vector2) -> Vector2:
	var point := offset
	if is_gun_separate():
		var shoulder := position + (sprite_offset + gun_pivot) * scale
		point = shoulder + (point - shoulder).rotated(_gun_root.rotation)
	if has_upper:
		var pivot := position + (sprite_offset + upper_pivot) * scale
		point = pivot + (point - pivot).rotated(_upper_root.rotation) + _upper_shift * scale
	return Vector2(point.x * facing, point.y)


func set_facing(direction: int) -> void:
	facing = -1 if direction < 0 else 1
	if has_sprites:
		_flip.scale.x = float(facing)
	elif _fallback != null:
		_fallback.scale.x = float(facing)


## 대체 도형의 몸통 색 (상태 표시용). 스프라이트 사용 중에는 영향 없음.
func set_fallback_color(color: Color) -> void:
	if _fallback == null:
		return
	var body := _fallback.get_node_or_null("Body") as Polygon2D
	if body != null:
		body.color = color
