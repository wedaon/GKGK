extends Node
## 배경(ShrineBackdrop)만 따로 찍는 스크린샷 — 지형·캐릭터 없이 하늘·달·섬·산이 어떻게 보이는지 확인용.
## 실행: godot --path . res://tests/backdrop_shots.tscn -- --out=<저장 폴더> [--wait=프레임수]
## 세 분위기(mountain · river · gate)를 차례로 찍는다.

var _out := "user://backdrop_shots"
var _wait := 90


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
		elif arg.begins_with("--wait="):
			_wait = int(arg.substr(7))
	DirAccess.make_dir_recursive_absolute(_out)
	for theme in ["mountain", "river", "gate"]:
		var backdrop := ShrineBackdrop.new()
		backdrop.theme = theme
		add_child(backdrop)
		for i in _wait:
			await get_tree().process_frame
		var path := _out.path_join("backdrop_%s.png" % theme)
		get_viewport().get_texture().get_image().save_png(path)
		print("saved ", path)
		backdrop.queue_free()
		await get_tree().process_frame
	get_tree().quit()
