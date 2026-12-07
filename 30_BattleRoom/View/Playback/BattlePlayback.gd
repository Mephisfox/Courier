class_name BattlePlayback
extends Node
## @GenDomain: [30_BattleRoom][Combat][Playback][Rev: 16] Reveal committed resources and insertion readiness and acknowledge playback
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
var action_actor := ""
var action_target := ""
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
			action_actor = fact["source"]
			action_target = fact.get("selected_target", "")
			flash = action_actor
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
			if not after.is_empty() and after["presentation"] == "guard" and fact.get("share_id", "") == "":
				flash = id
				caption = "%s 援护 %s" % [frame["units"][fact["source"]]["name"], unit["name"]]
				return 0.22
		"hit", "health_restored", "energy_changed", "resources":
			var prior_charge: int = fact.get("charge_before", unit["charge"])
			unit["energy"] = fact["energy"]
			unit["charge"] = fact["charge"]
			if fact.has("hp"):
				unit["hp"] = fact["hp"]
			if kind in ["hit", "health_restored"]:
				flash = id
				if kind == "hit":
					var label := "" if fact.get("confirms_hit", true) else "非命中伤害 · "
					caption = "%s · %s生命 −%d   精力 −%d" % [unit["name"], label, fact["actual_damage"], fact["actual_pose_damage"]]
				else:
					caption = "%s 获得回复" % unit["name"]
				return 0.28
			if prior_charge < unit.charge and BattleUnitState.charge_ready(unit):
				flash = id
				caption = "%s · 插入就绪" % unit["name"]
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
	return result


func _finish() -> void:
	playing = false
	action_actor = ""
	action_target = ""
	set_process(false)
	flash = ""
	frame = _final.duplicate(true)
	frame_changed.emit()
	completed.emit(_playback_id)
