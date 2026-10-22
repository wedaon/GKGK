class_name StoryStage
extends Control
## 이야기 무대 (프롤로그 · 사건 · 엔딩 · 에필로그): 저승문 앞 밤 풍경에 여우비가 서 있고,
## StoryScript 의 대사를 대화창으로 보여 주며 대사에 붙은 연출(쓰담쓰담하는 큰 손, 넋 불빛, 명부, 화관, 떡 …)을 움직인다.
## 무엇을 보여 줄지는 SaveGame.pending 의 "story"(장면 id 목록)와 "then"(끝나면 갈 씬)으로 받는다.
## 없으면 프롤로그 + 사건 → 게임(제1장). Esc 로 건너뛰면 남은 장면도 건너뛴다.
## 염라 할아범은 ChatGPT 이나리식 픽셀 그림(서기 · 몸을 숙여 쓰담쓰담) — 덩치가 산만 해서 갓 꼭대기가 화면 위로 넘친다.

const MAIN_SCENE := "res://scenes/main/main.tscn"
const TITLE_SCENE := "res://scenes/menu/title.tscn"
## 땅 윗면 (대화창 위로 여우비 발이 보이게 화면 위쪽에)
const GROUND_Y := 470.0
const SCENERY_SCALE := 1.6
const GATE_X := 900.0
const FOX_X := 500.0
const FOX_SCALE := 2.0
## 여우비 삿갓 꼭대기 (화면 좌표, 그림 칸 64줄 = 발에서 96점 위)
const HEAD := Vector2(FOX_X - 2.0, GROUND_Y - 96.0 * FOX_SCALE)
const SOUL_SIZE := 2.4
const LEDGER_NAMES := ["김순이", "박덕배", "이복동", "최말순", "정개똥", "한봉수"]

## 장면을 다 보여 준 뒤 (leave_scene 이 꺼져 있을 때만 — 테스트·스크린샷용)
signal finished

## 끝나면 "then" 씬으로 넘어간다 (끄면 finished 신호만)
@export var leave_scene := true

var sky: TitleSky
var dialog: StoryDialog
var _ground: StageGround
var _gate_light: GateLight
var _fox: CharacterVisual
var _hand: Yeomra
var _fx: StageFx
var _fade: ColorRect
var _sequence: Array = []
var _then := MAIN_SCENE
var _t := 0.0
## 여우비 움직임: 쓰담쓰담 찌부, 콩콩 뛰기
var _squish := 0.0
var _hop := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_sequence = SaveGame.pending.get("story", [&"prologue", &"incident"])
	_then = SaveGame.pending.get("then", MAIN_SCENE)
	SaveGame.pending.erase("story")
	SaveGame.pending.erase("then")
	sky = TitleSky.new()
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(sky)
	_gate_light = GateLight.new()
	_gate_light.position = Vector2(GATE_X, GROUND_Y)
	_gate_light.scale = Vector2.ONE * SCENERY_SCALE
	add_child(_gate_light)
	_ground = StageGround.new()
	_ground.position = Vector2(0, GROUND_Y)
	_ground.scale = Vector2.ONE * SCENERY_SCALE
	_ground.gate_x = GATE_X / SCENERY_SCALE
	add_child(_ground)
	_add_fox()
	_hand = Yeomra.new()
	# 쓰담쓰담 그림의 손끝(칸 32, 189)이 여우비 머리 위에 오도록: 손끝은 발에서 왼쪽 96점·위 66점 (×3)
	_hand.position = Vector2(HEAD.x + 96.0 * Yeomra.SCALE + 24.0, GROUND_Y + 2.0)
	_hand.lift = 1.0
	add_child(_hand)
	_fx = StageFx.new()  # 하트·화관은 손 위에
	add_child(_fx)
	_fade = ColorRect.new()
	_fade.color = Color(0.05, 0.03, 0.1, 1.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	dialog = StoryDialog.new()
	add_child(dialog)
	dialog.line_started.connect(func(_i: int, line: Array) -> void:
		if line.size() > 2:
			act(StringName(line[2])))
	Audio.play_music(&"title")
	_run()


func _add_fox() -> void:
	_fox = CharacterVisual.new()
	_fox.sprite_folder = "res://assets/sprites/player_inari"
	_fox.frame_size = 160
	_fox.sprite_offset = Vector2(0, -80)  # 칸 맨 아랫줄(발)이 노드 자리
	_fox.smooth_filter = false
	_fox.scale = Vector2.ONE * FOX_SCALE
	_fox.position = Vector2(FOX_X, GROUND_Y)
	add_child(_fox)
	_fox.setup(Player.LOWER_ANIMATIONS)
	_fox.set_facing(1)
	_fox.play(&"idle")
	var shadow := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(Vector2(cos(a) * 52.0, sin(a) * 9.0))
	shadow.polygon = pts
	shadow.color = Color(0.05, 0.03, 0.12, 0.45)
	shadow.position = Vector2(FOX_X, GROUND_Y + 2)
	add_child(shadow)
	move_child(shadow, _fox.get_index())


func _run() -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, 0.8)
	await tw.finished
	for id: StringName in _sequence:
		_prepare(id)
		await dialog.play(StoryScript.scene(id), false)
		if dialog.was_skipped():
			break
		await get_tree().create_timer(0.5).timeout
	if not leave_scene:
		finished.emit()
		return
	if _then == TITLE_SCENE:
		await _show_the_end()
	Audio.stop_music(0.8)
	tw = create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.8)
	await tw.finished
	get_tree().change_scene_to_file(_then)


## 장면이 시작될 때의 무대
func _prepare(id: StringName) -> void:
	match id:
		&"incident":
			_fx.clear_souls()
			_hand.lift = 1.0
		&"ending":
			sky.moon_scale = 1.3
			_gate_light.strength = 1.0
		&"epilogue":
			sky.moon_scale = 1.0


## 엔딩 마지막 카드 ("— 끝 —"), 클릭하면 바로 넘어간다
func _show_the_end() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 26
	add_child(layer)
	var card := TitleCard.new()
	layer.add_child(card)
	card.show_chapter("쓰담쓰담 넋길", "— 끝 —", "끝까지 함께해 줘서 고마워요")
	var wait := card.fade_in + card.hold
	while wait > 0.0:
		await get_tree().process_frame
		wait -= get_process_delta_time()
		if Input.is_action_just_pressed(&"shoot") or Input.is_action_just_pressed(&"jump"):
			break


func _process(delta: float) -> void:
	_t += delta
	_squish = maxf(0.0, _squish - delta * 3.0)
	_hop = maxf(0.0, _hop - delta)
	# 쓰담쓰담 찌부 + 콩콩 (가만히 있을 땐 정수배 그대로 — 픽셀이 고르게)
	var squash := sin(_squish * PI * 3.0) * 0.08 * _squish
	_fox.scale = Vector2(FOX_SCALE * (1.0 + squash * 0.6), FOX_SCALE * (1.0 - squash))
	var hop_y := -absf(sin(_hop * PI * 4.0)) * 22.0 * minf(_hop * 2.0, 1.0)
	_fox.position = Vector2(FOX_X, GROUND_Y + hop_y)


# ───────────────────────────── 연출 ─────────────────────────────

func act(action: StringName) -> void:
	match action:
		&"soul_enter":
			_fx.add_soul(Vector2(FOX_X + 70, GROUND_Y - 110), Vector2(GATE_X, GROUND_Y - 120), 0.0)
		&"hand_in":
			_tween_hand(0.0, 0.9)
		&"hand_out":
			_hand.patting = false
			_tween_hand(1.0, 0.8)
		&"pat":
			_pat()
		&"souls_parade":
			for i in 4:
				_fx.add_soul(Vector2(-40 - i * 70, GROUND_Y - 130 - (i % 2) * 30), Vector2(GATE_X, GROUND_Y - 120), i * 0.5)
		&"hurry":
			_hop = 1.0
			_fx.hurry()
		&"big_moon":
			create_tween().tween_property(sky, "moon_scale", 1.5, 2.0).set_trans(Tween.TRANS_SINE)
		&"empty":
			_fx.clear_souls()
			create_tween().tween_property(sky, "wisp_alpha", 0.0, 1.5)
			create_tween().tween_property(_gate_light, "strength", 0.3, 1.5)
			_look_around()
		&"ledger":
			_fx.ledger = 0.001
		&"ledger_off":
			_fx.ledger = -1.0
		&"souls_gather":
			create_tween().tween_property(sky, "wisp_alpha", 1.0, 1.5)
			_fx.gather_souls()
		&"crown":
			_fx.crown = 0.001
			_squish = 1.0
			_fx.hearts(HEAD + Vector2(0, -10), 3)
		&"mochi":
			_fx.give_mochi()
		&"souls_rise":
			_fx.rise()


func _tween_hand(to: float, time: float) -> void:
	create_tween().tween_property(_hand, "lift", to, time).set_trans(Tween.TRANS_CUBIC if to < 0.5 else Tween.TRANS_SINE).set_ease(Tween.EASE_OUT if to < 0.5 else Tween.EASE_IN)


## 쓰담쓰담: 손이 세 번 머리를 쓰다듬고, 그때마다 여우비가 찌부 + 하트
func _pat() -> void:
	_hand.patting = true
	if _hand.lift > 0.5:
		_tween_hand(0.0, 0.6)
		await get_tree().create_timer(0.6).timeout
	for i in 3:
		var tw := create_tween()
		tw.tween_property(_hand, "pat", 1.0, 0.22).set_trans(Tween.TRANS_SINE)
		tw.tween_property(_hand, "pat", 0.0, 0.26).set_trans(Tween.TRANS_SINE)
		await get_tree().create_timer(0.2).timeout
		_squish = 1.0
		_fx.hearts(HEAD + Vector2(randf_range(-30, 30), 0), 2)
		Audio.play(&"ui_move")
		await get_tree().create_timer(0.3).timeout


## 넋이 하나도 오지 않자 두리번두리번
func _look_around() -> void:
	for facing in [-1, 1, -1, 1]:
		await get_tree().create_timer(0.45).timeout
		_fox.set_facing(facing)


# ───────────────────────────── 무대 그림 ─────────────────────────────

## 땅(눈 덮인 돌) · 저승문 · 피안화 (타이틀 풍경과 같은 픽셀 그림, 저승문은 게임의 장 끝 문 그림)
class StageGround:
	extends Node2D
	var gate_x := 560.0
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var o := Vector2.ZERO
		var tiles := int(1400.0 / LevelProps.PX) + 2
		LevelProps.px(self, o, 0, 0, tiles, 2, LevelProps.STONE_H)
		LevelProps.px(self, o, 0, 2, tiles, 3, LevelProps.STONE_L)
		LevelProps.px(self, o, 0, 5, tiles, 6, LevelProps.STONE_M)
		LevelProps.px(self, o, 0, 11, tiles, 60, LevelProps.STONE_D)
		for k in tiles / 6:
			var x := k * 6 + LevelProps.hashi(k, 3) % 3
			LevelProps.px(self, o, x, 1 + LevelProps.hashi(k, 5) % 2, 2, 1, Color("dff3ff"))
			LevelProps.px(self, o, x + 1, 7 + LevelProps.hashi(k, 9) % 4, 3, 1, LevelProps.STONE_L)
		LevelProps.exit_gate(self, Vector2(gate_x, 0))
		for k in 14:
			var x := 14.0 + k * 30.0 + float(LevelProps.hashi(k, 11) % 14)
			if absf(x - gate_x) < 40.0:
				continue
			_lily(Vector2(x, 0), sin(_t * 1.6 + k))

	func _lily(feet: Vector2, sway: float) -> void:
		var o := LevelProps.snap(feet)
		LevelProps.px(self, o, 0, -8, 1, 8, Color("3f7a5a"))
		var h := Vector2(o.x + roundf(sway) * LevelProps.PX, o.y)
		LevelProps.px(self, h, -2, -11, 5, 2, Color("e8344e"))
		LevelProps.px(self, h, -3, -12, 1, 1, Color("ff6a7e"))
		LevelProps.px(self, h, 3, -12, 1, 1, Color("ff6a7e"))
		LevelProps.px(self, h, -1, -13, 3, 2, Color("ff5068"))
		LevelProps.px(self, h, 0, -14, 1, 1, Color("ffd0d8"))


## 저승문 안쪽 빛 장막 (더하기 섞기). strength 0~1
class GateLight:
	extends Node2D
	var strength := 1.0
	var _t := 0.0

	func _ready() -> void:
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = add
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var spirit := Color(0.7, 0.95, 1.0)
		var base := Vector2(0, -5 * LevelProps.PX)
		var half := 26.0 * LevelProps.PX
		var height := 72.0 * LevelProps.PX
		_gradient(-half, half, base.y, base.y - height, Color(spirit, 0.14 * strength))
		for i in 7:
			var phase := fposmod(_t * 0.07 + i * 0.143, 1.0)
			var x := -half + phase * half * 2.0
			var w := 6.0 + 4.0 * sin(i * 1.7 + _t)
			_gradient(x - w, x + w, base.y, base.y - height * (0.7 + 0.3 * sin(i + _t * 0.5)), Color(spirit, 0.16 * sin(phase * PI) * strength))
		LevelProps.soft_blob(self, base, Vector2(half * 1.4, half * 0.35), Color(spirit, 0.28 * strength))

	func _gradient(x1: float, x2: float, y_bottom: float, y_top: float, color: Color) -> void:
		draw_polygon(PackedVector2Array([Vector2(x1, y_bottom), Vector2(x2, y_bottom), Vector2(x2, y_top), Vector2(x1, y_top)]),
			PackedColorArray([color, color, Color(color, 0.0), Color(color, 0.0)]))


## 염라 할아범: ChatGPT 가 여우비와 같은 이나리식 픽셀 그림으로 그린 것 (assets/sprites/yeomra/, 원본 spirit-sniper/assets-src/yeomra).
## 칸 256점, 발 = 칸 아래 가운데, 왼쪽을 본다. 덩치가 산만 해서 3배로 세우면 갓 꼭대기가 화면 위로 살짝 넘친다.
## lift 0 = 서 있음, 1 = 없음 (투명해지며 나타나고 사라진다). patting 이면 몸을 숙여 손을 내민 그림, pat 0~1 = 손을 내려누르는 정도.
class Yeomra:
	extends Node2D
	const SCALE := 3.0
	const CELL := 256.0
	var lift := 1.0
	var pat := 0.0
	var patting := false
	var _stand: Texture2D
	var _pat: Texture2D

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_stand = load("res://assets/sprites/yeomra/stand.png")
		_pat = load("res://assets/sprites/yeomra/pat.png")

	func _process(_delta: float) -> void:
		modulate.a = 1.0 - lift
		visible = lift < 0.99
		queue_redraw()

	func _draw() -> void:
		var tex := _pat if patting else _stand
		var press := roundf(pat * 3.0) * SCALE  # 손을 누를 때 몸이 그림 3점까지 내려간다
		draw_texture_rect(tex, Rect2(Vector2(-CELL * 0.5, -CELL) * SCALE + Vector2(0, press), Vector2(CELL, CELL) * SCALE), false)


## 넋 불빛 · 하트 · 화관 · 떡 · 명부 · 수호룡의 빛 (무대 위에 떠 있는 작은 것들)
class StageFx:
	extends Node2D
	const HEART := Color("ff7fa8")
	const HEART_L := Color("ffd0e0")
	## 명부 펼침 정도 (-1 이면 접혀 사라지는 중, 0 이면 없음)
	var ledger := 0.0
	## 화관이 씌워진 뒤 시간 (0 이면 없음)
	var crown := 0.0
	## {"pos", "from", "to", "delay", "t", "speed", "variant", "seed", "state"}
	var _souls: Array[Dictionary] = []
	var _hearts: Array[Dictionary] = []
	var _mochi: Array[Dictionary] = []
	var _ribbon := -1.0
	var _t := 0.0

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

	func add_soul(from: Vector2, to: Vector2, delay: float, speed: float = 0.35) -> void:
		var seed := _souls.size() * 1.7 + 0.3
		_souls.append({"pos": from, "from": from, "to": to, "delay": delay, "t": 0.0, "speed": speed,
			"variant": _souls.size(), "seed": seed, "state": &"enter"})

	func clear_souls() -> void:
		_souls.clear()

	## 빨리빨리: 지금 문으로 가는 넋들이 허둥지둥 빨라진다
	func hurry() -> void:
		for soul in _souls:
			soul["speed"] = float(soul["speed"]) * 2.4

	## 숨어 있던 넋들이 문 앞에 모인다 (여우비 둘레 반원)
	func gather_souls() -> void:
		_souls.clear()
		for i in 8:
			var a := PI + (i + 0.5) * PI / 8.0
			var spot := Vector2(StoryStage.FOX_X + 150.0 + cos(a) * 230.0, StoryStage.GROUND_Y - 150.0 + sin(a) * 90.0 + 60.0)
			var hidden_at := Vector2(StoryStage.GATE_X + (i - 4) * 40.0, StoryStage.GROUND_Y - 20.0)
			_souls.append({"pos": hidden_at, "from": hidden_at, "to": spot, "delay": i * 0.15, "t": 0.0, "speed": 0.6,
				"variant": i, "seed": i * 1.3, "state": &"stay"})

	func give_mochi() -> void:
		for i in _souls.size():
			_mochi.append({"soul": i, "t": -i * 0.12})

	## 수호룡의 빛이 문에서 하늘로 휘감아 오르고, 넋들이 그 뒤를 따라 올라간다
	func rise() -> void:
		_ribbon = 0.0
		for i in _souls.size():
			var soul: Dictionary = _souls[i]
			soul["state"] = &"rise"
			soul["from"] = soul["pos"]
			soul["t"] = -0.6 - i * 0.18

	func hearts(at: Vector2, count: int) -> void:
		for i in count:
			_hearts.append({"pos": at + Vector2(randf_range(-26, 26), randf_range(-6, 6)), "t": -i * 0.12, "drift": randf_range(-14, 14)})

	func _process(delta: float) -> void:
		_t += delta
		if ledger > 0.0:
			ledger = minf(ledger + delta * 3.0, 1.0)
		elif ledger < 0.0:
			ledger = minf(ledger + delta * 3.0, 0.0)
		if crown > 0.0:
			crown += delta
		if _ribbon >= 0.0:
			_ribbon += delta / 3.2
		for soul in _souls:
			soul["t"] += delta
			var t: float = soul["t"]
			match soul["state"]:
				&"enter":  # 문 안으로 들어가 사라진다
					var k := clampf((t - float(soul["delay"])) * float(soul["speed"]), 0.0, 1.0)
					soul["pos"] = (soul["from"] as Vector2).lerp(soul["to"], smoothstep(0.0, 1.0, k)) + Vector2(0, sin(t * 2.0 + float(soul["seed"])) * 6.0)
					soul["alpha"] = 1.0 - smoothstep(0.8, 1.0, k)
				&"stay":  # 모여서 둥실
					var k := clampf((t - float(soul["delay"])) * float(soul["speed"]), 0.0, 1.0)
					soul["pos"] = (soul["from"] as Vector2).lerp(soul["to"], smoothstep(0.0, 1.0, k)) + Vector2(0, sin(t * 1.8 + float(soul["seed"])) * 5.0)
					soul["alpha"] = smoothstep(0.0, 0.4, k)
				&"rise":
					var k := clampf(t / 3.0, 0.0, 1.0)
					var top := Vector2(StoryStage.GATE_X + 200.0, -80.0)
					soul["pos"] = (soul["from"] as Vector2).lerp(top, k * k) + Vector2(sin(k * 9.0 + float(soul["seed"])) * 30.0 * (1.0 - k), 0)
					soul["alpha"] = 1.0 - smoothstep(0.7, 1.0, k)
		for i in range(_hearts.size() - 1, -1, -1):
			_hearts[i]["t"] += delta
			if _hearts[i]["t"] > 1.2:
				_hearts.remove_at(i)
		for m in _mochi:
			m["t"] += delta
		queue_redraw()

	func _draw() -> void:
		if _ribbon >= 0.0 and _ribbon < 1.3:
			_draw_ribbon(_ribbon)
		for i in _souls.size():
			var soul: Dictionary = _souls[i]
			var alpha: float = soul.get("alpha", 0.0)
			if alpha > 0.01:
				SoulTrail.draw_soul(self, soul["pos"], int(soul["variant"]), _t + float(soul["seed"]), alpha, 0.0, StoryStage.SOUL_SIZE)
		for m in _mochi:
			_draw_mochi(m)
		for h in _hearts:
			var t: float = h["t"]
			if t < 0.0:
				continue
			var p: Vector2 = (h["pos"] as Vector2) + Vector2(float(h["drift"]) * t, -70.0 * t)
			_heart(p, 9.0 * (0.6 + minf(t * 4.0, 0.4)), 1.0 - smoothstep(0.7, 1.2, t))
		if crown > 0.0:
			_draw_crown(StoryStage.HEAD + Vector2(0, 10), minf(crown * 4.0, 1.0))
		if ledger != 0.0:
			_draw_ledger(absf(ledger))

	func _heart(c: Vector2, r: float, alpha: float) -> void:
		var col := Color(HEART, alpha)
		r *= 1.4
		draw_circle(c + Vector2(-r * 0.5, 0), r * 0.55, col, true, -1.0, true)
		draw_circle(c + Vector2(r * 0.5, 0), r * 0.55, col, true, -1.0, true)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 1.02, r * 0.15), c + Vector2(r * 1.02, r * 0.15), c + Vector2(0, r * 1.15)]), col)
		draw_circle(c + Vector2(-r * 0.62, -r * 0.12), r * 0.18, Color(HEART_L, alpha), true, -1.0, true)

	## 피안화 화관: 삿갓 위에 붉은 꽃 일곱 송이와 초록 잎
	func _draw_crown(c: Vector2, k: float) -> void:
		var pop := 1.0 + sin(minf(k, 1.0) * PI) * 0.25
		for i in 7:
			var x := (i - 3) * 13.0 * pop
			var y := absf(i - 3) * 2.5
			var p := c + Vector2(x, y)
			draw_circle(p + Vector2(0, 5), 5.0, Color("3f7a5a"), true, -1.0, true)
			for petal in 5:
				var a := -PI * 0.5 + petal * TAU / 5.0
				draw_circle(p + Vector2.from_angle(a) * 4.0, 3.4, Color("e8344e"), true, -1.0, true)
			draw_circle(p, 2.4, Color("ff8a9a"), true, -1.0, true)
			draw_circle(p + Vector2(-1, -1), 1.0, Color("ffe0e6"), true, -1.0, true)
		if crown < 0.6:  # 씌워지는 순간 반짝
			var s := crown / 0.6
			for i in 6:
				var dir := Vector2.from_angle(i * TAU / 6.0)
				draw_circle(c + dir * (20.0 + 40.0 * s), 3.0 * (1.0 - s), Color(1, 0.95, 0.8, 1.0 - s), true, -1.0, true)

	## 넋 머리 위로 떡이 퐁 → 냠 (작아지며 넋 속으로)
	func _draw_mochi(m: Dictionary) -> void:
		var t: float = m["t"]
		var i: int = m["soul"]
		if t < 0.0 or i >= _souls.size() or t > 2.2:
			return
		var soul: Dictionary = _souls[i]
		var above: Vector2 = (soul["pos"] as Vector2) + Vector2(0, -26.0 + 8.0 * smoothstep(1.2, 2.0, t))
		var s := minf(t * 5.0, 1.0) * (1.0 - smoothstep(1.4, 2.0, t))
		if s <= 0.0:
			return
		draw_circle(above + Vector2(0, 2), 9.0 * s, Color("e8d8d0"), true, -1.0, true)
		draw_circle(above, 9.0 * s, Color("fffaf4"), true, -1.0, true)
		draw_circle(above + Vector2(-3, -3) * s, 2.5 * s, Color(1, 1, 1), true, -1.0, true)
		draw_circle(above + Vector2(3, 1) * s, 2.0 * s, Color("ffb6c8"), true, -1.0, true)

	## 수호룡의 빛: 문에서 하늘로 휘감아 오르는 긴 빛줄기 (용 그림이 생기기 전의 자리)
	func _draw_ribbon(k: float) -> void:
		var head := clampf(k, 0.0, 1.0)
		var fade := 1.0 - smoothstep(1.0, 1.3, k)
		var start := Vector2(StoryStage.GATE_X, StoryStage.GROUND_Y - 140.0)
		var points := 60
		for i in points:
			var u := float(i) / float(points - 1) * head
			var p := start.lerp(Vector2(StoryStage.GATE_X + 200.0, -120.0), u) + Vector2(sin(u * 11.0 - _t * 3.0) * 70.0 * (1.0 - u * 0.5), 0)
			var w := 14.0 * (0.4 + 0.6 * (u / maxf(head, 0.01)))
			LevelProps.soft_blob(self, p, Vector2(w, w) * 2.2, Color(0.7, 0.95, 1.0, 0.12 * fade))
			draw_circle(p, w * 0.35, Color(1.0, 0.96, 0.82, 0.55 * fade), true, -1.0, true)

	## 명부: 가운데 두루마리에 넋들의 이름이 흐릿하게 깜빡인다
	func _draw_ledger(k: float) -> void:
		var c := Vector2(640, 175)
		var size := Vector2(340, 190) * Vector2(k, 1.0)
		var rect := Rect2(c - size * 0.5, size)
		draw_rect(rect.grow(6), Color(0.1, 0.05, 0.15, 0.35))
		draw_rect(rect, Color("f6ecd6"))
		draw_rect(Rect2(rect.position.x - 10, rect.position.y - 8, 12, size.y + 16), Color("6e4e36"))
		draw_rect(Rect2(rect.end.x - 2, rect.position.y - 8, 12, size.y + 16), Color("6e4e36"))
		if k < 0.95:
			return
		var font := ThemeDB.fallback_font
		draw_string(font, rect.position + Vector2(0, 38), "명  부", HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, Color("8c1c34"))
		for i in StoryStage.LEDGER_NAMES.size():
			var col := i % 2
			var row := i / 2
			var flicker := 0.15 + 0.85 * absf(sin(_t * (2.3 + i * 0.7) + i * 1.9)) * (0.5 + 0.5 * sin(_t * 0.9 + i))
			var pos := rect.position + Vector2(40 + col * 150, 82 + row * 38)
			draw_string(font, pos, StoryStage.LEDGER_NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.25, 0.15, 0.2, flicker))
