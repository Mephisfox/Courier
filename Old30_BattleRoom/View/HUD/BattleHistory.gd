class_name BattleHistory
extends VBoxContainer
## @GenDomain: [30_BattleRoom][Combat][View][Rev: 2] Show committed rounds and skill executions in order
## @GenChain: [Committed facts and unit names] -> (append rows and expose selected fact details) -> [Player battle history]
## @GenUnit: Return: Chronological round, skill and personal Finish rows
## @Invariant: Authority: History presentation | LegalPath: Read a committed publication | Never: Depend on how much of the playback was revealed

@onready var _scroll: ScrollContainer = $Scroll
@onready var _rows: VBoxContainer = $Scroll/Rows
@onready var _detail: Label = $Detail


func append_publication(facts: Array, units: Dictionary) -> void:
	var old_count := _rows.get_child_count()
	for fact: Dictionary in facts:
		match fact.get("kind"):
			"round_started": _add_round(fact)
			"action_started": _add_skill(fact, units)
			"turn_finished":
				if fact.get("turn_kind") != "inserted":
					_add_finish(fact, units)
	if old_count != _rows.get_child_count():
		_scroll_to_latest.call_deferred()


func _add_round(fact: Dictionary) -> void:
	var label := Label.new()
	var side := "我方" if fact.get("side") == "ally" else "敌方"
	label.text = "──  第 %s 轮 · %s  ──" % [fact["round"], side]
	label.add_theme_color_override("font_color", Color(0.36, 0.33, 0.39))
	label.add_theme_font_size_override("font_size", 13)
	_rows.add_child(label)


func _add_skill(fact: Dictionary, units: Dictionary) -> void:
	var actor := _unit_name(units, str(fact.get("source", "")))
	var skill := str(fact.get("name", fact.get("skill", "")))
	var marker := "⚡" if fact.get("turn_kind") == "inserted" and str(fact.get("parent_action_id", "")).is_empty() else "•"
	var target := str(fact.get("selected_target", ""))
	var target_name := "全体" if target.is_empty() else _unit_name(units, target)
	var detail := "%s · %s → %s\n回合 %s" % [actor, skill, target_name, str(fact.get("turn_id", "")).get_file()]
	_add_row("%s  %s · %s" % [marker, actor, skill], detail)


func _add_finish(fact: Dictionary, units: Dictionary) -> void:
	var actor := _unit_name(units, str(fact.get("actor", "")))
	var detail := "%s的个人回合结束\n回合 %s" % [actor, str(fact.get("turn_id", "")).get_file()]
	_add_row("✓  %s结束回合" % actor, detail)


func _add_row(title: String, detail: String) -> void:
	var row := Button.new()
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.text = title
	row.tooltip_text = detail
	row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_theme_font_size_override("font_size", 13)
	row.pressed.connect(func() -> void: _detail.text = detail)
	_rows.add_child(row)


func _scroll_to_latest() -> void:
	_scroll.ensure_control_visible(_rows.get_child(_rows.get_child_count() - 1))


func _unit_name(units: Dictionary, actor: String) -> String:
	return str(units.get(actor, {}).get("name", actor))
