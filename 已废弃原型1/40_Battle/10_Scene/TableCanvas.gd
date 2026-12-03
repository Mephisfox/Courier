extends Control
## @GenDomain: [40_Battle][Combat][View][Rev: 3] TableCanvas renders the presentation frame
## @GenChain: [Scene control geometry and presentation frame] -> (draw unit, card and meter states) -> [Battle HUD]
## @GenUnit: Return: Rendered units, cards and controls
## @Invariant: Authority: Table visual appearance | LegalPath: Draw the supplied frame at scene-defined positions | Never: Commit combat state

const Catalog := preload("res://100_Content/content_catalog.gd")
const BG := Color("#f7f6f2")
const TEXT := Color("#45404a")
const ACTIONS := ["skill_1", "skill_2", "defend"]
const ACTION_LABELS := ["技能 1", "技能 2", "防御"]
const CARD_BODY := [Vector2(55, 25), Vector2(236, 7), Vector2(238, 96),
	Vector2(224, 103), Vector2(59, 103), Vector2(40, 76)]
const CARD_BANNER := [Vector2(55, 25), Vector2(236, 7), Vector2(237, 49), Vector2(75, 49)]
const CRESCENT := [Vector2(53, 14), Vector2(33, 17), Vector2(16, 26), Vector2(6, 43),
	Vector2(2, 58), Vector2(3, 77), Vector2(13, 95), Vector2(30, 105), Vector2(46, 109),
	Vector2(66, 106), Vector2(84, 96), Vector2(94, 83), Vector2(100, 66), Vector2(83, 75),
	Vector2(68, 79), Vector2(54, 77), Vector2(41, 71), Vector2(30, 58), Vector2(26, 43),
	Vector2(30, 30), Vector2(40, 19)]

var frame: Dictionary = {}
var aim := ""
var flash := ""
var caption := ""
var hint := ""
var action_available: Dictionary = {}
var selected_action := ""
var selected_actor := ""
var ally_rects: Array[Rect2] = []
var card_rects: Array[Rect2] = []
var enemy_rects: Array[Rect2] = []
var enemy_meter_rects: Array[Rect2] = []
var action_rects: Array[Rect2] = []


func _draw() -> void:
	if frame.is_empty():
		return
	_text(Vector2(34, 51), "第 %d 轮" % frame["round"], 26)
	if frame["phase"] == "finished":
		_text(Vector2(34, 84), "战斗胜利" if frame["winner"] == "ally" else "战斗失败", 22)
	elif not frame["offer"].is_empty():
		_text(Vector2(34, 84), "补位窗口", 21)
	elif frame["phase"] == "player":
		var suffix := " · " + String(frame["units"][selected_actor]["name"]) if frame["units"].has(selected_actor) else ""
		_text(Vector2(34, 84), "我方回合" + suffix, 19)
	else:
		_text(Vector2(34, 84), "敌方回合", 19)
	_text(Vector2(34, 117), hint, 17, -1, Color("#7b5351"))
	_text(Vector2(34, 148), caption, 18)

	for slot in range(4):
		var id: String = frame["allies"][slot]
		_unit(ally_rects[slot], id, selected_actor)
		_card(slot, id, selected_actor == id)
	var timer_unit := Catalog.encounter(frame["encounter"]).timer_unit
	for index in range(enemy_rects.size()):
		var id: String = frame["enemies"][index]
		var unit: Dictionary = frame["units"][id]
		_unit(enemy_rects[index], id, "")
		_enemy_bars(enemy_meter_rects[index], unit, index == 1, unit["definition"] == timer_unit)
	for index in range(ACTIONS.size()):
		_action(index)
	var reserve: String = frame["reserve"]
	_text(Vector2(35, 555), "待机  %s" % (frame["units"][reserve]["name"] if not reserve.is_empty() else "已入场"), 16)


func _unit(rect: Rect2, id: String, actor: String) -> void:
	var unit: Dictionary = frame["units"][id]
	var dead := int(unit["hp"]) == 0
	var fill := Color("#eeeded") if unit["side"] == "enemy" else Color("#eaeeef")
	var border := Color("#acb5bb")
	if dead:
		fill = Color("#f2eeeb")
		border = Color("#d5cbc8")
	elif id == flash:
		fill = Color("#ffd8bd")
		border = Color("#d67a54")
	elif id == aim:
		fill = Color("#f8e7dd")
		border = Color("#b55463")
	elif id == actor:
		border = Color("#c26b83")
	draw_rect(rect, fill)
	draw_rect(rect, border, false, 2.0)
	if dead:
		draw_line(rect.position, rect.end, border, 1.0)
		draw_line(Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y), border, 1.0)
	var label_width := maxf(125.0, rect.size.x)
	_text(Vector2(rect.get_center().x - label_width * 0.5, rect.end.y + 20), "阵亡" if dead else unit["name"], 15, label_width)
	var guarding: bool = unit["bindings"].values().any(func(binding):
		return binding.get("presentation") == "guard" and binding.get("round") == frame["round"])
	if not dead and guarding:
		_text(Vector2(rect.get_center().x - 45.0, rect.position.y - 9), "援护中", 14, 90, Color("#915a68"))


func _enemy_bars(rect: Rect2, unit: Dictionary, large: bool, timed: bool) -> void:
	draw_rect(rect, Color("#302b32"))
	var height := 8.0 if large else 5.0
	_energy(Rect2(rect.position + Vector2(5, 6), Vector2(rect.size.x - 10, height)), int(unit["energy"]))
	_meter(Rect2(rect.position + Vector2(5, rect.size.y - height - 5), Vector2(rect.size.x - 10, height)),
		float(unit["hp"]) / float(unit["max_hp"]))
	if timed:
		var center := rect.position + Vector2(-26, 19)
		draw_circle(center, 17.5, Color("#aab2b7"), true, -1.0, true)
		draw_circle(center, 16, Color("#ececeb") if frame["boss_timer"] > 0 else Color("#f3c0a6"), true, -1.0, true)
		_text(center + Vector2(-16, 5), str(frame["boss_timer"]), 16, 32)


func _card(slot: int, id: String, active: bool) -> void:
	var unit: Dictionary = frame["units"][id]
	var origin := card_rects[slot].position + Vector2(0, 0 if active else 8)
	var dead := int(unit["hp"]) == 0
	_polygon(CARD_BODY, origin + Vector2(0, 3), Color("#ddd7d5"))
	_polygon(CARD_BODY, origin, Color("#211f27") if not dead else Color("#3e383c"))
	_polygon(CARD_BANNER, origin, Color("#b53660") if active else Color("#423647"))
	_polygon(CRESCENT, origin, Color("#62535a"))
	var charge := float(unit["charge"]) / 100.0
	if charge > 0.0 and not dead:
		var low_y := lerpf(110.0, 13.0, charge)
		var clip := Rect2(0, low_y, 101, 111 - low_y)
		var bounds := PackedVector2Array([clip.position, Vector2(clip.end.x, clip.position.y), clip.end, Vector2(clip.position.x, clip.end.y)])
		for part in Geometry2D.intersect_polygons(PackedVector2Array(CRESCENT), bounds):
			_polygon(part, origin, Color("#ffab71") if charge >= 1.0 else Color("#ec874d"))
	draw_circle(origin + Vector2(45.4, 42), 32.5, Color("#302630"), true, -1.0, true)
	draw_circle(origin + Vector2(45.4, 42), 30.5, BG, true, -1.0, true)
	draw_rect(Rect2(origin + Vector2(6, 7), Vector2(22, 20)), Color("#201c22"))
	_text(origin + Vector2(6, 23), str(slot + 1), 15, 22, Color("#fff7ef"))
	_text(origin + Vector2(87, 33), unit["name"], 16, -1, Color("#fff1e6"))
	_energy(Rect2(origin + Vector2(88, 48), Vector2(101, 7)), int(unit["energy"]))
	_meter(Rect2(origin + Vector2(88, 61), Vector2(101, 5)), float(unit["hp"]) / float(unit["max_hp"]))
	var hp_label := "点头像补位" if dead and not String(frame["reserve"]).is_empty() else "%d / %d" % [unit["hp"], unit["max_hp"]]
	if not dead and charge >= 1.0:
		hp_label = "%s · 就绪" % hp_label
	_text(origin + Vector2(88, 80), hp_label, 13, -1, Color("#c4e779"))
	if not dead and frame["phase"] == "player" and int(frame["action_uses"].get(id, 0)) == 0:
		_text(origin + Vector2(88, 99), "本回合已行动", 12, -1, Color("#d8c5ce"))


func _action(index: int) -> void:
	var action_id: String = ACTIONS[index]
	var bounds := action_rects[index]
	var center := bounds.get_center()
	var radius := bounds.size.x * 0.5
	var enabled := bool(action_available.get(action_id, false))
	var selected := selected_action == action_id
	draw_circle(center, radius, Color("#ab6b7c") if selected else Color("#b8bfc2"), true, -1.0, true)
	draw_circle(center, radius - 1.5, Color("#eee0e2") if selected else (Color("#ececeb") if enabled else BG), true, -1.0, true)
	_text(center + Vector2(-radius, 5), ACTION_LABELS[index], 15 if radius >= 30 else 13, radius * 2,
		TEXT if enabled else Color("#82878b"))


func _energy(rect: Rect2, value: int) -> void:
	var segment := (rect.size.x - 9.0) / 4.0
	for index in range(4):
		var amount := clampf(float(value - index * 10) / 10.0, 0.0, 1.0)
		var cell := Rect2(rect.position + Vector2(index * (segment + 3), 0), Vector2(segment, rect.size.y))
		draw_rect(cell, Color("#52443d"))
		if amount > 0.0:
			draw_rect(Rect2(cell.position, Vector2(cell.size.x * amount, cell.size.y)), Color("#ec985e"))


func _meter(rect: Rect2, amount: float) -> void:
	draw_rect(rect, Color("#414631"))
	if amount > 0.0:
		draw_rect(Rect2(rect.position, Vector2(rect.size.x * amount, rect.size.y)), Color("#b4d962"))


func _polygon(points: Variant, origin: Vector2, color: Color) -> void:
	var vertices := PackedVector2Array()
	for point: Vector2 in points:
		vertices.append(origin + point * 0.84)
	draw_colored_polygon(vertices, color)


func _text(baseline: Vector2, value: String, font_size: int, width: float = -1.0, color: Color = TEXT) -> void:
	draw_string(get_theme_default_font(), baseline, value,
		HORIZONTAL_ALIGNMENT_CENTER if width > 0 else HORIZONTAL_ALIGNMENT_LEFT, width, font_size, color)
