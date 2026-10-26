extends Control
## 타이틀 화면: 밤하늘 · 도리이 · 달을 겨누는 여우비, 귀여운 메뉴.
## 이어하기(저장된 체크포인트) · 처음부터(프롤로그 이야기부터) · 장 선택(열린 장) · 설정 · 그만하기
## 고르면 SaveGame.pending 에 시작 지점을 적고 메인 씬(처음부터면 이야기 무대)으로 넘어간다.

const MAIN_SCENE := "res://scenes/main/main.tscn"
const STORY_SCENE := "res://scenes/story/story.tscn"
## 처음부터 시작할 때 프롤로그(염라대왕 쓰담쓰담) 이야기 무대를 보여 줄지 — 2026-10-26 사용자 요청으로 꺼 둠
const PLAY_PROLOGUE := false
## 게임 이름 (가제, STORY.md)
const GAME_TITLE := "쓰담쓰담 넋길"
const GAME_SUBTITLE := "— 사라진 넋을 찾아서 —"
const GROUND_Y := 640.0
const CHARACTER_X := 975.0
## 여우비 그림 1점 = 화면 3점 (정수배라 픽셀이 고르게)
const CHARACTER_SCALE := 3.0

var buttons: Dictionary = {}
var _menu: VBoxContainer
var _settings: SettingsPanel
var _chapters: PanelContainer
var _confirm: PanelContainer
var _fade: ColorRect
var _logo: Control
var _visual: CharacterVisual
var _busy := false
var _t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.make()
	var sky := TitleSky.new()
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(sky)
	var scenery := TitleScenery.new()
	scenery.position = Vector2(0, GROUND_Y)
	scenery.scale = Vector2.ONE * 1.6
	add_child(scenery)
	_add_character()
	_add_logo()
	_add_menu()
	_add_hint()
	_settings = SettingsPanel.new()
	_settings.hide()
	_settings.closed.connect(func() -> void: _show_menu(buttons[&"settings"]))
	_center(_settings)
	_chapters = _make_chapter_panel()
	_confirm = _make_confirm_panel()
	_fade = ColorRect.new()
	_fade.color = Color(0.05, 0.03, 0.1, 1.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	create_tween().tween_property(_fade, "color:a", 0.0, 0.8)
	Audio.play_music(&"title")
	_refresh()
	_first_button().grab_focus()


func _process(delta: float) -> void:
	_t += delta
	if _logo:
		_logo.position.y = 70.0 + sin(_t * 1.6) * 6.0


# ───────────────────────────── 화면 구성 ─────────────────────────────

## 여우비: 게임 캐릭터 그림 그대로(이나리식 온몸 그림), 저승문 앞에 선 모습
func _add_character() -> void:
	_visual = CharacterVisual.new()
	_visual.sprite_folder = "res://assets/sprites/player_inari"
	_visual.frame_size = 160
	_visual.sprite_offset = Vector2(0, -80)  # 칸 맨 아랫줄(발)이 노드 자리
	_visual.smooth_filter = false
	_visual.scale = Vector2.ONE * CHARACTER_SCALE
	_visual.position = Vector2(CHARACTER_X, GROUND_Y)
	add_child(_visual)
	_visual.setup(Player.LOWER_ANIMATIONS)
	_visual.set_facing(1)
	_visual.play(&"idle")  # 조준 그림(꺾어 만든 것)은 크게 키우면 어색해서 서기 그림
	# 발밑 그림자
	var shadow := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(Vector2(cos(a) * 46.0, sin(a) * 8.0))
	shadow.polygon = pts
	shadow.color = Color(0.05, 0.03, 0.12, 0.45)
	shadow.position = Vector2(CHARACTER_X, GROUND_Y + 2)
	add_child(shadow)
	move_child(shadow, _visual.get_index())


## 로고: 크림색 큰 글자 + 첫 글자 위 여우 귀
func _add_logo() -> void:
	_logo = Control.new()
	_logo.position = Vector2(92, 70)
	add_child(_logo)
	for side: float in [0.0, 1.0]:  # 여우 귀: 첫 글자 "쓰" 위에 쫑긋 (진한 테두리 · 주황 · 안쪽 크림 · 검은 귀끝)
		var x := 2.0 + side * 40.0
		var lean := -5.0 if side == 0.0 else 5.0
		var rim := Polygon2D.new()
		rim.polygon = PackedVector2Array([Vector2(x - 4, 38), Vector2(x + 17 + lean, -14), Vector2(x + 38, 38)])
		rim.color = Color("3a2050")
		_logo.add_child(rim)
		var ear := Polygon2D.new()
		ear.polygon = PackedVector2Array([Vector2(x + 2, 34), Vector2(x + 17 + lean, -4), Vector2(x + 32, 34)])
		ear.color = UiTheme.ORANGE
		_logo.add_child(ear)
		var inner := Polygon2D.new()
		inner.polygon = PackedVector2Array([Vector2(x + 10, 32), Vector2(x + 17 + lean * 0.6, 10), Vector2(x + 24, 32)])
		inner.color = Color("ffe0c4")
		_logo.add_child(inner)
		var tip := Polygon2D.new()
		tip.polygon = PackedVector2Array([Vector2(x + 12 + lean * 0.8, 6), Vector2(x + 17 + lean, -4), Vector2(x + 22 + lean * 0.8, 6)])
		tip.color = Color("4a2a2a")
		_logo.add_child(tip)
	var title := Label.new()
	title.text = GAME_TITLE
	title.add_theme_font_size_override("font_size", 78)
	title.add_theme_color_override("font_color", UiTheme.CREAM)
	title.add_theme_color_override("font_outline_color", Color("3a2050"))
	title.add_theme_constant_override("outline_size", 16)
	title.add_theme_color_override("font_shadow_color", Color(0.95, 0.45, 0.4, 0.55))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 6)
	title.position = Vector2(0, 10)
	_logo.add_child(title)
	_logo.move_child(title, 0)  # 귀가 글자 위에 겹쳐 보이게
	var sub := Label.new()
	sub.text = GAME_SUBTITLE
	sub.add_theme_font_size_override("font_size", 22)
	sub.add_theme_color_override("font_color", Color("ffd9c2"))
	sub.add_theme_color_override("font_outline_color", Color("3a2050"))
	sub.add_theme_constant_override("outline_size", 7)
	sub.position = Vector2(14, 118)
	_logo.add_child(sub)


func _add_menu() -> void:
	_menu = VBoxContainer.new()
	_menu.position = Vector2(110, 236)
	_menu.add_theme_constant_override("separation", 12)
	add_child(_menu)
	for item in [[&"continue", "이어하기", _on_continue], [&"new", "처음부터", _on_new_game], [&"chapters", "장 선택", _on_chapters],
			[&"settings", "설정", _on_settings], [&"quit", "그만하기", _on_quit]]:
		var b := Button.new()
		b.text = item[1]
		b.custom_minimum_size = Vector2(330, 56)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		var action: Callable = item[2]
		b.pressed.connect(func() -> void:
			if _busy:
				return
			Audio.play(&"ui_confirm")
			action.call())
		UiTheme.bounce(b)
		_menu.add_child(b)
		buttons[item[0]] = b


func _add_hint() -> void:
	var hint := Label.new()
	hint.text = "마우스로 조준 · 클릭으로 쏘기 · Esc 잠시 멈춤"
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(1, 0.95, 0.9, 0.75))
	hint.add_theme_color_override("font_outline_color", Color("2a1840"))
	hint.add_theme_constant_override("outline_size", 6)
	hint.position = Vector2(112, 672)
	add_child(hint)


## 화면 가운데에 놓는 창 (설정 · 장 선택 · 확인)
func _center(panel: Control) -> void:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	c.add_child(panel)


func _make_chapter_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.hide()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title := Label.new()
	title.text = "장 선택"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", UiTheme.ORANGE)
	box.add_child(title)
	for i in LevelCatalog.count():
		var info := LevelCatalog.get_level(i)
		var b := Button.new()
		b.name = "Chapter%d" % i
		b.text = "%s  %s" % [info["chapter"], info["title"]]
		b.custom_minimum_size = Vector2(380, 54)
		var index := i
		b.pressed.connect(func() -> void:
			Audio.play(&"ui_confirm")
			_start(index))
		UiTheme.bounce(b)
		box.add_child(b)
	var back := Button.new()
	back.text = "돌아가기"
	back.custom_minimum_size = Vector2(220, 50)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func() -> void:
		Audio.play(&"ui_back")
		_show_menu(buttons[&"chapters"]))
	UiTheme.bounce(back)
	box.add_child(back)
	_center(panel)
	return panel


func _make_confirm_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.hide()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	var text := Label.new()
	text.text = "처음부터 시작할까요?\n이어하던 자리는 사라져요 (열린 장은 남아요)"
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(text)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	var yes := Button.new()
	yes.name = "Yes"
	yes.text = "시작!"
	yes.custom_minimum_size = Vector2(170, 52)
	yes.pressed.connect(func() -> void:
		Audio.play(&"ui_confirm")
		_start(0, null, true))
	var no := Button.new()
	no.text = "아니요"
	no.custom_minimum_size = Vector2(170, 52)
	no.pressed.connect(func() -> void:
		Audio.play(&"ui_back")
		_show_menu(buttons[&"new"]))
	for b in [yes, no]:
		UiTheme.bounce(b)
		row.add_child(b)
	_center(panel)
	return panel


# ───────────────────────────── 메뉴 동작 ─────────────────────────────

## 저장 상태에 따라 이어하기·장 선택을 켜고 끈다
func _refresh() -> void:
	var progress := SaveGame.load_progress()
	var cont: Button = buttons[&"continue"]
	cont.disabled = progress.is_empty()
	if not progress.is_empty():
		var info := LevelCatalog.get_level(clampi(int(progress["chapter"]), 0, LevelCatalog.count() - 1))
		cont.text = "이어하기 · %s" % info["chapter"]
	else:
		cont.text = "이어하기"
	var unlocked := SaveGame.unlocked_chapter()
	buttons[&"chapters"].disabled = unlocked <= 0 and progress.is_empty()
	for i in LevelCatalog.count():
		var b := _chapters.find_child("Chapter%d" % i, true, false) as Button
		if b:
			b.disabled = i > unlocked


func _first_button() -> Button:
	for key in [&"continue", &"new"]:
		var b: Button = buttons[key]
		if not b.disabled:
			return b
	return buttons[&"new"]


func _show_menu(focus: Button = null) -> void:
	_menu.show()
	_settings.hide()
	_chapters.hide()
	_confirm.hide()
	(focus if focus else _first_button()).grab_focus()


func _open(panel: Control) -> void:
	_menu.hide()
	panel.show()
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2.ONE * 0.88
	create_tween().tween_property(panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var first := panel.find_children("*", "Button", true, false)
	for b in first:
		if not (b as Button).disabled:
			(b as Button).grab_focus()
			break


func _on_continue() -> void:
	var progress := SaveGame.load_progress()
	if not progress.is_empty():
		_start(int(progress["chapter"]), progress["feet"])


func _on_new_game() -> void:
	if SaveGame.load_progress().is_empty():
		_start(0, null, true)
	else:
		_open(_confirm)


func _on_chapters() -> void:
	_open(_chapters)


func _on_settings() -> void:
	_menu.hide()
	_settings.open()


func _on_quit() -> void:
	get_tree().quit()


## 게임 시작: 시작 지점을 적어 두고 화면을 어둡게 한 뒤 메인 씬으로.
## prologue 면 본 이야기를 모두 잊고 프롤로그·사건 이야기 무대를 거쳐 제1장으로.
func _start(chapter: int, feet: Variant = null, prologue: bool = false) -> void:
	if _busy:
		return
	_busy = true
	SaveGame.pending = {"chapter": chapter}
	if feet != null:
		SaveGame.pending["feet"] = feet
	var scene := MAIN_SCENE
	if prologue and PLAY_PROLOGUE:
		SaveGame.reset_story()
		SaveGame.pending["story"] = [&"prologue", &"incident"]
		SaveGame.pending["then"] = MAIN_SCENE
		scene = STORY_SCENE
	Audio.stop_music(0.6)
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.55)
	await tw.finished
	get_tree().change_scene_to_file(scene)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel"):
		return
	if _chapters.visible or _confirm.visible:
		get_viewport().set_input_as_handled()
		Audio.play(&"ui_back")
		_show_menu()
