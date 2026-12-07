class_name BattleHistory
extends HBoxContainer
## Recent committed casts, independent of hit count and playback speed.

const CAPACITY := 8
const SLOT_LABELS := {"skill_1": "S1", "skill_2": "S2", "defend": "D", "ultimate": "U"}
var _entries: Array[Dictionary] = []

func _ready() -> void:
	for index in CAPACITY:
		var cell := Button.new()
		cell.custom_minimum_size = Vector2(26, 26)
		cell.add_theme_font_size_override("font_size", 11)
		cell.focus_mode = Control.FOCUS_NONE
		cell.pressed.connect(_show_detail.bind(index))
		add_child(cell)
	_present()

func append_publication(facts: Array, units: Dictionary, catalog: BattleCatalog) -> void:
	for fact: Dictionary in facts:
		if fact.get("kind") != "action_started":
			continue
		var actor: Dictionary = units[fact.source]
		var target: Dictionary = units.get(fact.get("selected_target", ""), {})
		var skill := catalog.skill(fact.skill)
		var label: String = SLOT_LABELS.get(skill.slot(), fact.name.left(2)) if skill != null else fact.name.left(2)
		var detail := "%s · %s → %s" % [actor.name, fact.name, target.get("name", "全体")]
		if fact.get("action_kind") == "insertion":
			detail = "插入 · " + detail
		_entries.append({"label": label, "detail": detail})
		if _entries.size() > CAPACITY:
			_entries.pop_front()
		%HistoryDetail.hide()
	_present()

func _present() -> void:
	for index in CAPACITY:
		var cell := get_child(index) as Button
		var entry: Dictionary = _entries[index] if index < _entries.size() else {}
		cell.text = entry.get("label", "")
		cell.tooltip_text = entry.get("detail", "")
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE if entry.is_empty() else Control.MOUSE_FILTER_STOP

func _show_detail(index: int) -> void:
	var detail: String = _entries[index].detail
	%HistoryDetail.visible = not %HistoryDetail.visible or %HistoryDetail.text != detail
	%HistoryDetail.text = detail
