extends RefCounted
## @GenDomain: [40_Battle][Combat][Interpreter][Rev: 1] RuleInterpreter evaluates active rules at one flow boundary
## @GenChain: [Declared event with live candidate] -> (collect, order and evaluate instances) -> [Immediate operations and derived requests]
## @GenUnit: Return: Candidate changes for the supplying flow
## @Invariant: Authority: Rule selection and precedence within one event | LegalPath: Dispatch through the owning flow | Never: Advance the action or turn here

const Context := preload("res://40_Battle/30_Resolution/20_Interpreter/RuleContext.gd")
const Operations := preload("res://40_Battle/30_Resolution/30_Operations/RuleOperations.gd")
const Catalog := preload("res://100_Content/content_catalog.gd")
const Definition := preload("res://40_Battle/Rule/RuleDefinition.gd")


static func dispatch(event_name: String, table: Dictionary, facts: Array[Dictionary],
		queue: Array[Dictionary], event: Dictionary) -> void:
	var owners: Array = (table["allies"] + table["enemies"]).filter(func(id): return table["units"][id]["hp"] > 0)
	if not String(table["reserve"]).is_empty():
		owners.append(table["reserve"])
	for id in [event.get("source", ""), event.get("target", "")]:
		if table["units"].has(id) and id not in owners:
			owners.append(id)
	var callbacks: Array[Dictionary] = []
	for owner: String in owners:
		var unit: Dictionary = table["units"][owner]
		for rule_id: String in Catalog.unit(unit["definition"]).grants:
			var definition := Catalog.rule(rule_id)
			for entry: Dictionary in definition.entries:
				if entry["event"] == event_name and _in_scope(entry["scope"], owner, table, event):
					callbacks.append({"definition": definition, "owner": owner, "entry": entry,
						"priority": entry.get("priority", 0), "order": callbacks.size()})
	callbacks.sort_custom(func(a, b):
		return a["order"] < b["order"] if a["priority"] == b["priority"] else a["priority"] < b["priority"])
	for callback in callbacks:
		var definition: Definition = callback["definition"]
		var owner: String = callback["owner"]
		var entry: Dictionary = callback["entry"]
		if not _in_scope(entry["scope"], owner, table, event):
			continue
		if entry["conditions"].all(func(condition): return Context.matches(condition, event, table, owner, definition.id)):
			for operation: Dictionary in entry["operations"]:
				Operations.apply(operation, definition, owner, event, table, facts, queue)


static func _in_scope(scope: String, owner: String, table: Dictionary, event: Dictionary) -> bool:
	match scope:
		"source": return owner == event.get("source")
		"target": return owner == event.get("target")
		"field_and_reserve":
			if owner == table["reserve"]:
				return true
	return (owner in table["allies"] or owner in table["enemies"]) and table["units"][owner]["hp"] > 0
