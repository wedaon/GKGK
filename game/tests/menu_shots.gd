extends Node
## 메뉴 화면 스크린샷 (렌더링이 필요하므로 --headless 없이 실행)
## 실행: godot --path . res://tests/menu_shots.tscn -- --out=<저장 폴더>
## 찍는 것: 타이틀(저장 없음) · 타이틀(저장 있음) · 장 선택 · 설정 · 게임 중 일시정지
## 실제 저장 파일은 건드리지 않는다 (테스트용 파일 사용).

var _out := "user://menu_shots"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.path = "user://shots_save.cfg"
	Settings.path = "user://shots_settings.cfg"
	SaveGame.clear()
	# 1) 저장 없는 타이틀
	var title: Control = load("res://scenes/menu/title.tscn").instantiate()
	add_child(title)
	await _wait(70)
	await _shot("title_fresh")
	title.queue_free()
	await _wait(2)
	# 2) 저장 있는 타이틀 + 장 선택 + 설정
	SaveGame.save_progress(1, Vector2(320, 448))
	title = load("res://scenes/menu/title.tscn").instantiate()
	add_child(title)
	await _wait(70)
	await _shot("title_saved")
	title.call("_on_chapters")
	await _wait(20)
	await _shot("title_chapters")
	title.call("_show_menu")
	title.call("_on_settings")
	await _wait(20)
	await _shot("title_settings")
	title.queue_free()
	await _wait(2)
	# 3) 게임 중 일시정지
	var main: Node = load("res://scenes/main/main.tscn").instantiate()
	main.set("return_to_title", false)
	main.set("story_enabled", false)
	add_child(main)
	await _wait(200)
	(main.get("pause_menu") as PauseMenu).open()
	await _wait(20)
	await _shot("pause")
	(main.get("pause_menu") as PauseMenu).resume()
	await _wait(10)
	await _shot("hud_lives3")
	# 목숨 둘을 잃은 뒤 (쓰러졌다 체크포인트에서 다시)
	var player := main.get("player") as Player
	for k in 2:
		player.die()
		await _wait(150)
	await _shot("hud_lives1")
	SaveGame.clear()
	get_tree().quit()


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(_out.path_join(name + ".png"))
	print("saved ", name)
