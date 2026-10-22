extends Node
## 이펙트 그림 고르기용 비교 화면 (렌더링이 필요하므로 --headless 없이)
## 실행: godot --path . res://tests/vfx_compare.tscn -- --out=<폴더>
## 실제 게임 화면(제1장 넋의 입구) 위에 후보 그림을 진행 순서대로 나란히 세워 찍는다.
## 줄마다: 그림 그대로(부드러운 필터) / 게임 픽셀 크기(그림 1점 = 월드 2px)로 줄여 또렷하게.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")

var _out := "user://vfx_compare"


## 스트립 한 칸을 정해진 크기로 그리는 정지 그림
class Still:
	extends Node2D
	var texture: Texture2D
	var frame: int = 0
	var frame_size: float = 128.0
	var draw_size: float = 64.0
	var tint: Color = Color.WHITE
	var additive := false

	func _ready() -> void:
		if additive:
			var add := CanvasItemMaterial.new()
			add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			material = add

	func _draw() -> void:
		var region := Rect2(frame * frame_size, 0.0, frame_size, frame_size) if texture.get_width() > texture.get_height() else Rect2(Vector2.ZERO, texture.get_size())
		draw_texture_rect_region(texture, Rect2(Vector2.ONE * -draw_size * 0.5, Vector2.ONE * draw_size), region, tint)


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.path = "user://shots_save.cfg"
	SaveGame.clear()
	var main := MAIN_SCENE.instantiate()
	main.story_enabled = false
	(main.get_node("Level") as AsciiLevel).spawn_enemies = false
	main.get_node("HUD").visible = false
	main.get_node("Overlay").visible = false
	add_child(main)
	var player := main.get_node("Player") as Player
	var level := main.get_node("Level") as AsciiLevel
	var camera := main.get_node("GameCamera") as GameCamera
	player.set_checkpoint_feet(level.standing_spot_near(4.5 * 32.0))
	player.respawn()
	player.rifle.use_aim_override = true
	player.rifle.aim_override = player.global_position + Vector2(300, 0)
	camera.snap_to_target()
	for i in 30:
		await get_tree().process_frame
	var center := player.global_position + Vector2(150, -40)
	var holder := Node2D.new()
	holder.z_index = 20
	main.add_child(holder)
	# 1) 처치 섬광 (붉은 X) — 그대로 / 픽셀
	var cross := SpriteFx.tex("red_cross.png")
	_row(holder, cross, 192.0, [3, 5, 7, 9, 12], center + Vector2(-140, -40), 119.0, false, false)
	_row(holder, _pixelated(cross, 192, 60), 60.0, [3, 5, 7, 9, 12], center + Vector2(-140, 70), 119.0, true, false)
	await _wait_shot("compare_kill")
	for c in holder.get_children():
		c.queue_free()
	await get_tree().process_frame
	# 2) 벽 탄착 (노란 번개) · Kenney 섬광 · 흰 연기 — 그대로 / 픽셀
	var spark := SpriteFx.tex("spark_hit.png")
	_row(holder, spark, 128.0, [2, 4, 6, 9], center + Vector2(-140, -70), 54.0, false, false)
	_row(holder, _pixelated(spark, 128, 28), 28.0, [2, 4, 6, 9], center + Vector2(-140, -10), 54.0, true, false)
	var flashes: Array = []
	for k in 3:
		flashes.append(SpriteFx.tex("flash_%d.png" % k))
	for k in 3:
		var s := Still.new()
		s.texture = flashes[k]
		s.frame_size = 64.0
		s.draw_size = 26.0
		s.tint = Color(1.0, 0.85, 0.6)
		s.additive = true
		s.position = center + Vector2(-140 + k * 60, 50)
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		holder.add_child(s)
	for k in 3:
		var puff := Still.new()
		puff.texture = SpriteFx.tex("puff_white_%d.png" % k)
		puff.frame_size = 64.0
		puff.draw_size = 24.0 + k * 6.0
		puff.tint = Color(1, 1, 1, 0.5)
		puff.position = center + Vector2(40 + k * 60, 50)
		puff.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		holder.add_child(puff)
	for k in 3:
		var pf := Still.new()
		pf.texture = _pixelated(flashes[k], 64, 13)
		pf.frame_size = 13.0
		pf.draw_size = 26.0
		pf.tint = Color(1.0, 0.85, 0.6)
		pf.additive = true
		pf.position = center + Vector2(-140 + k * 60, 100)
		pf.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		holder.add_child(pf)
	for k in 3:
		var pp := Still.new()
		pp.texture = _pixelated(SpriteFx.tex("puff_white_%d.png" % k), 64, 12 + k * 3)
		pp.frame_size = 12.0 + k * 3
		pp.draw_size = 24.0 + k * 6.0
		pp.tint = Color(1, 1, 1, 0.5)
		pp.position = center + Vector2(40 + k * 60, 100)
		pp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		holder.add_child(pp)
	await _wait_shot("compare_wall_muzzle")
	get_tree().quit()


func _row(holder: Node2D, texture: Texture2D, frame_size: float, frames: Array, start: Vector2, size: float, pixel: bool, additive: bool) -> void:
	for i in frames.size():
		var s := Still.new()
		s.texture = texture
		s.frame = frames[i]
		s.frame_size = frame_size
		s.draw_size = size
		s.additive = additive
		s.position = start + Vector2(i * (size * 0.8 + 8.0), 0)
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if pixel else CanvasItem.TEXTURE_FILTER_LINEAR
		holder.add_child(s)


## 스트립(또는 한 장)을 칸마다 to 점으로 줄이고 투명도를 몇 단계로 끊어 픽셀 그림처럼
func _pixelated(texture: Texture2D, from: int, to: int) -> Texture2D:
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	var frames := maxi(1, image.get_width() / from)
	image.resize(frames * to, to, Image.INTERPOLATE_LANCZOS)
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			var a := 0.0 if c.a < 0.15 else (0.45 if c.a < 0.5 else (0.75 if c.a < 0.8 else 1.0))
			image.set_pixel(x, y, Color(c, a))
	return ImageTexture.create_from_image(image)


func _wait_shot(shot_name: String) -> void:
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(shot_name + ".png"))
	print("saved ", shot_name)
