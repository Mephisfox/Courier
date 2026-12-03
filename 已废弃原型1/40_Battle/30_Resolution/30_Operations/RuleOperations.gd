extends RefCounted
## @GenDomain: [40_Battle][Combat][Operation][Rev: 1] RuleOperations applies validated rule operations to a candidate
## @GenChain: [Operation, bound event and rule instance] -> (apply defined mutation) -> [Updated context, facts or action request]
## @GenUnit: Return: Updated candidate and chronological facts
## @Invariant: Authority: Semantics of exposed rule operations | LegalPath: Use the supplied context and facts | Never: Execute an action from inside a rule callback

const Definition := preload("res://40_Battle/Rule/RuleDefinition.gd")
const Context := preload("res://40_Battle/30_Resolution/20_Interpreter/RuleContext.gd")
const Catalog := preload("res://100_Content/content_catalog.gd")
const Resources := preload("res://40_Battle/30_Resolution/30_Operations/ResourceOperations.gd")


static func bind(table: Dictionary, facts: Array[Dictionary], owner: String, target: String, rule_id: String) -> void:
	var definition := Catalog.rule(rule_id)
	var binding := {"target": target, "round": table["round"], "presentation": definition.binding_presentation}
	table["units"][owner]["bindings"][rule_id] = binding
	facts.append({"kind": "binding_set", "source": owner, "target": target, "round": binding["round"],
		"rule": rule_id, "presentation": binding["presentation"]})


static func apply(operation: Dictionary, definition: Definition, owner: String, event: Dictionary,
		table: Dictionary, facts: Array[Dictionary], queue: Array[Dictionary]) -> void:
	var context_target: Variant = Context.read(operation.get("target"), event, table, owner, definition.id)
	var target: String = context_target if context_target is String else ""
	var unit: Dictionary = table["units"].get(target, {})
	match operation["op"]:
		"redirect_hit":
			if not unit.is_empty() and unit["hp"] > 0 and unit["side"] == event["target_side"] and target in table["allies"] + table["enemies"]:
				event["target"] = target
				event["redirected"] = target != event["original"]
		"set_damage_taken_percent":
			if not unit.is_empty() and unit["hp"] > 0:
				unit["damage_modifiers"]["%s/%s" % [owner, definition.id]] = {
					"owner": owner, "rule": definition.id, "percent": operation["percent"], "round": table["round"],
				}
		"scale_damage":
			event["pending_damage"] = floori(float(event["pending_damage"]) * int(operation["percent"]) / 100.0)
		"split_damage":
			if target != event["target"] and not unit.is_empty() and unit["hp"] > 0 and unit["side"] == event["target_side"] and target in table["allies"] + table["enemies"]:
				var portion := floori(float(event["pending_damage"]) * int(operation["percent"]) / 100.0)
				if portion > 0:
					event["pending_damage"] -= portion
					var portions: Dictionary = event["split_portions"]
					portions[target] = int(portions.get(target, 0)) + portion
		"change_count":
			_change_count(operation, definition, owner, event, table, facts)
		"change_energy":
			if not unit.is_empty() and unit["hp"] > 0:
				var amount: int = Context.read(operation["amount"], event, table, owner, definition.id)
				if Resources.change_energy(unit, amount) != 0:
					Resources.record(facts, unit)
		"ensure_charge":
			if not unit.is_empty() and unit["hp"] > 0:
				var previous: int = unit["charge"]
				unit["charge"] = maxi(previous, operation["amount"])
				if unit["charge"] != previous:
					Resources.record(facts, unit)
		"request_action":
			queue.append({"kind": "derived", "actor": owner, "skill": operation["skill"],
				"target": target, "rule": definition.id})


static func _change_count(operation: Dictionary, definition: Definition, owner: String, event: Dictionary,
		table: Dictionary, facts: Array[Dictionary]) -> void:
	var unit: Dictionary = table["units"][owner]
	var previous: int = unit["rules"][definition.id]
	var count := clampi(previous + int(operation["amount"]), 0, definition.max_count)
	if count == previous:
		return
	unit["rules"][definition.id] = count
	match operation.get("record", ""):
		"rule_applied":
			facts.append({"kind": "rule_applied", "rule": definition.id, "label": definition.display_name,
				"target": owner, "uses": count, "hit": event["index"]})
		"rule_stacks":
			facts.append({"kind": "rule_stacks", "rule": definition.id, "target": owner, "stacks": count})
		"entry_charge":
			facts.append({"kind": "entry_charge", "rule": definition.id, "target": owner,
				"stacks": count, "charge": unit["charge"]})
