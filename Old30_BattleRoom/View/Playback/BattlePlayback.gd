class_name BattlePlayback
extends Node
## @GenDomain: [30_BattleRoom][Combat][Playback][Rev: 15] Reveal committed resources and equipped ultimate counters and acknowledge playback
## @GenChain: [Committed checkpoints and facts] -> (project enemy seats and reveal resource, Power and formation changes in order) -> [Presentation frame, facts and completion signal]
## @GenUnit: Return: Presented frame or final committed frame on skip
## @Invariant: Authority: Presentation cursor and frame | LegalPath: Use checkpoint projection at rest and formation facts during playback | Never: Compact the frame from HP changes alone or write the table

signal frame_changed
signal fact_revealed(fact: Dictionary, revealed_caption: String)
signal completed(playback_id: String)

var catalog: BattleCatalog
var frame: Dictionary = {}
var flash := ""
var caption := ""
var playing := false

var _final: Dictionary
var _facts: Array
var _index := 0
var _delay := 0.0
var _playback_id := ""


func _ready() -> void:
	set_process(false)


func show_checkpoint(table: Dictionary) -> void:
	frame = _project_frame(table)
	frame_changed.emit()


func start(previous: Dictionary, final: Dictionary, facts: Array, playback_id: String) -> void:
	frame = _project_frame(previous)
	_final = _project_frame(final)
	_facts = facts.duplicate(true)
	_index = 0
	_playback_id = playback_id
	_delay = 0.08
	flash = ""
	caption = ""
	playing = true
	set_process(true)
	frame_changed.emit()


func skip() -> void:
	if playing:
		_finish()


func _process(delta: float) -> void:
	_delay -= delta
	while playing and _delay <= 0.0:
		if _index >= _facts.size():
			_finish()
			return
		var fact: Dictionary = _facts[_index]
		_index += 1
		var hold := _reveal(fact)
		_delay += hold
		frame_changed.emit()
		fact_revealed.emit(fact.duplicate(true), caption if hold > 0.0 else "")


func _reveal(fact: Dictionary) -> float:
	var kind: String = fact["kind"]
	var id: String = fact["recipient"] if kind in ["hit", "unit_defeated", "health_restored", "energy_changed"] else fact.get("target", "")
	var unit: Dictionary = frame["units"].get(id, {})
	flash = ""
	match kind:
		"action_started":
			flash = fact["source"]
			caption = "%s · %s" % [frame["units"][flash]["name"], fact["name"]]
			return 0.24
		"power_changed", "power_expired":
			var before: Dictionary = fact["before"]
			var after: Dictionary = fact["after"]
			var mount := before if after.is_empty() else after
			if mount["ownership"] == "unit":
				if after.is_empty():
					unit["powers"].erase(fact["power_key"])
				else:
					unit["powers"][fact["power_key"]] = after.duplicate(true)
			if not before.is_empty() and not after.is_empty() and before["count"] != after["count"]:
				var power_name: String = after["display_name"]
				flash = id
				if after["count"] < before["count"]:
					caption = "%s · %s" % [unit["name"], fact["operation_source"].get("reaction_name", power_name)]
					return 0.14
				caption = "%s · %s 计数 %d" % [unit["name"], power_name, after["count"]]
				return 0.18
			if not after.is_empty() and after["presentation"] == "guard" and fact.get("share_id", "") == "":
				flash = id
				caption = "%s 援护 %s" % [frame["units"][fact["source"]]["name"], unit["name"]]
				return 0.22
		"hit", "health_restored", "energy_changed", "resources":
			var prior_charge: int = fact.get("charge_before", unit["charge"])
			unit["energy"] = fact["energy"]
			unit["charge"] = fact["charge"]
			if fact.has("hp") and kind != "energy_changed":
				unit["hp"] = fact["hp"]
				flash = id
				if kind == "hit":
					var label := "" if fact.get("confirms_hit", true) else "非命中伤害 · "
					caption = "%s · %s生命 −%d   精力 −%d" % [unit["name"], label, fact["actual_damage"], fact["actual_pose_damage"]]
				else:
					caption = "%s 获得回复" % unit["name"]
				return 0.28
			if kind in ["resources", "energy_changed"] and unit["side"] == "ally" and prior_charge < unit.get("ultimate_cost", 0) \
					and unit["charge"] >= unit["ultimate_cost"]:
				flash = id
				caption = "%s · 大招就绪" % unit["name"]
				return 0.24
		"ultimate_counter_changed":
			unit.ultimate_counter.remaining = fact.remaining
			unit.ultimate_counter.ready_source = fact.source_fact if fact.remaining == 0 else {}
		"unit_defeated":
			caption = "%s 阵亡" % unit["name"]
			return 0.24
		"formation_changed":
			frame["enemy_seats"] = fact["enemy_seats"].duplicate()
		"round_started":
			frame["round"] = fact["round"]
		"unit_entered":
			frame["allies"][fact["slot"]] = fact["entered_unit"]
			frame["reserve"] = ""
			flash = fact["entered_unit"]
			caption = "%s 补位" % frame["units"][flash]["name"]
			return 0.28
	return 0.0


func _project_frame(table: Dictionary) -> Dictionary:
	var result := table.duplicate(true)
	if not result.is_empty():
		result["enemy_seats"] = BattleFormation.living(table, "enemy")
		for unit: Dictionary in result["units"].values():
			var ultimate := catalog.unit(unit.definition).equipped_skill("ultimate") if catalog != null else null
			if ultimate != null and not ultimate.uses_counter():
				unit["ultimate_cost"] = ultimate.charge_cost
	return result


func _finish() -> void:
	playing = false
	set_process(false)
	flash = ""
	frame = _final.duplicate(true)
	frame_changed.emit()
	completed.emit(_playback_id)
