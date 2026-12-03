extends Node
## @GenDomain: [40_Battle][Combat][View][Rev: 2] ShotPlayback reveals committed facts
## @GenChain: [Before frame and committed facts] -> (reveal each fact) -> [Presentation frame and completion signal]
## @GenUnit: Return: Presented frame or final committed frame on skip
## @Invariant: Authority: Presentation cursor and frame | LegalPath: Copy and reveal committed facts | Never: Mutate the table or accept gameplay commands

signal frame_changed
signal completed(table_id: String, generation: int)

var frame: Dictionary = {}
var flash := ""
var caption := ""
var playing := false

var _final: Dictionary
var _facts: Array
var _index := 0
var _delay := 0.0
var _generation := 0


func _ready() -> void:
	set_process(false)


func show_checkpoint(table: Dictionary) -> void:
	frame = table.duplicate(true)
	frame_changed.emit()


func start(previous: Dictionary, final: Dictionary, facts: Array, generation: int) -> void:
	frame = previous.duplicate(true)
	_final = final
	_facts = facts
	_index = 0
	_generation = generation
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
		_delay += _reveal(fact)
		frame_changed.emit()


func _reveal(fact: Dictionary) -> float:
	var id: String = fact.get("target", "")
	var unit: Dictionary = frame["units"].get(id, {})
	flash = ""
	match fact["kind"]:
		"shot":
			flash = fact["source"]
			caption = "%s · %s" % [frame["units"][flash]["name"], fact["name"]]
			return 0.24
		"binding_set":
			flash = fact["source"]
			unit = frame["units"][flash]
			unit["bindings"][fact["rule"]] = {
				"target": id, "round": fact["round"], "presentation": fact["presentation"],
			}
			if fact["presentation"] == "guard":
				caption = "%s 援护 %s" % [unit["name"], frame["units"][id]["name"]]
				return 0.22
		"target_resolved":
			if fact["guarded"]:
				flash = id
				caption = "%s 替 %s 接下攻击" % [unit["name"], frame["units"][fact["original"]]["name"]]
				return 0.26
		"rule_applied":
			unit["rules"][fact["rule"]] = fact["uses"]
			caption = "%s · %s" % [unit["name"], fact["label"]]
			return 0.14
		"rule_stacks":
			unit["rules"][fact["rule"]] = fact["stacks"]
			caption = "%s · 阵亡套装 %d 层" % [unit["name"], fact["stacks"]]
			return 0.18
		"entry_charge":
			unit["rules"][fact["rule"]] = fact["stacks"]
			unit["charge"] = fact["charge"]
			flash = id
			caption = "%s · 大招就绪" % unit["name"]
			return 0.24
		"action_spent":
			frame["action_uses"][id] = fact["remaining"]
		"hit", "heal", "resources":
			unit["energy"] = fact["energy"]
			unit["charge"] = fact["charge"]
			if fact.has("hp"):
				unit["hp"] = fact["hp"]
				flash = id
				caption = "%s · 生命 −%d   精力 −%d" % [unit["name"], fact["actual_damage"], fact["pose"]] if fact["kind"] == "hit" else "%s 获得回复" % unit["name"]
				return 0.28
		"defeat":
			caption = "%s 阵亡" % unit["name"]
			return 0.24
		"boss_timer":
			frame["boss_timer"] = fact["value"]
		"round":
			frame["round"] = fact["value"]
		"replacement":
			frame["allies"][fact["slot"]] = fact["reserve"]
			frame["reserve"] = ""
			flash = fact["reserve"]
			caption = "%s 补位" % frame["units"][flash]["name"]
			return 0.28
	return 0.0


func _finish() -> void:
	playing = false
	set_process(false)
	flash = ""
	frame = _final.duplicate(true)
	frame_changed.emit()
	completed.emit(String(frame["table_id"]), _generation)
