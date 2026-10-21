class_name SpriteSheetLoader
extends RefCounted
## 애니메이션별 가로 스트립 PNG → SpriteFrames.
## 파일 규칙:  <폴더>/<애니메이션 이름>.png
##   높이 = 프레임 크기(48px), 가로 = 프레임 크기 × 프레임 수 (프레임 수는 가로 길이로 자동 계산)
## specs: { &"idle": {"fps": 8.0, "loop": true}, ... }


## 폴더에서 specs 에 적힌 애니메이션 파일을 찾아 SpriteFrames 를 만든다. 찾은 파일이 없으면 빈 SpriteFrames.
static func build(folder: String, specs: Dictionary, frame_size: int) -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	for anim_name in specs:
		var path := folder.path_join(String(anim_name) + ".png")
		if not ResourceLoader.exists(path):
			continue
		var texture := load(path) as Texture2D
		var spec: Dictionary = specs[anim_name]
		add_strip(frames, anim_name, texture, frame_size, float(spec.get("fps", 10.0)), bool(spec.get("loop", true)))
	return frames


## 가로 스트립 텍스처 하나를 애니메이션으로 추가하고 추가한 프레임 수를 돌려준다.
static func add_strip(frames: SpriteFrames, anim_name: StringName, texture: Texture2D,
		frame_size: int, fps: float, loop: bool) -> int:
	if texture == null or frame_size <= 0:
		return 0
	var count := texture.get_width() / frame_size
	if count <= 0 or texture.get_height() < frame_size:
		push_warning("스프라이트 '%s' 크기 %dx%d 가 프레임 %dpx 규칙과 맞지 않습니다." % [
			anim_name, texture.get_width(), texture.get_height(), frame_size])
		return 0
	if texture.get_width() % frame_size != 0:
		push_warning("스프라이트 '%s' 가로 %dpx 가 %dpx 의 배수가 아니라 끝 %dpx 를 버립니다." % [
			anim_name, texture.get_width(), frame_size, texture.get_width() % frame_size])
	frames.add_animation(anim_name)
	frames.set_animation_speed(anim_name, fps)
	frames.set_animation_loop(anim_name, loop)
	for i in count:
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = Rect2(i * frame_size, 0, frame_size, frame_size)
		frames.add_frame(anim_name, atlas)
	return count
