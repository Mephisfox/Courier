extends RefCounted
## @GenDomain: [40_Battle][Combat][ActionFlow][Rev: 1] ActionFlow validates and executes one shot action
## @GenChain: [Scheduled shot] -> (pay cost, apply skill operation and send rule events) -> [Updated table and ordered facts]
## @GenUnit: Return: Shared target availability or ordered skill effects | SafeOverflow: Reject an unavailable shot before paying
## @Invariant: Authority: Shot cost, targeting and action consumption | LegalPath: Execute only after validating the current table | Never: Advance regular turn progress for a derived action

const Catalog := preload("res://100_Content/content_catalog.gd")
const SkillDef := preload("res://100_Content/skill_def.gd")
const TurnFlow := preload("res://40_Battle/30_Resolution/10_Flow/TurnFlow.gd")
const HitFlow := preload("res://40_Battle/30_Resolution/10_Flow/HitFlow.gd")
const Interpreter := preload("res://40_Battle/30_Resolution/20_Interpreter/RuleInterpreter.gd")
const Resources := preload("res://40_Battle/30_Resolution/30_Operations/ResourceOperations.gd")
const Rules := preload("res://40_Battle/30_Resolution/30_Operations/RuleOperations.gd")


static func skill_for(table: Dictionary, actor: String, slot: String) -> SkillDef:
	if not table["units"].has(actor):
		return null
	var definition := Catalog.unit(table["units"][actor]["definition"])
	return Catalog.skill(definition.skill_id(slot))


static func targets_for(table: Dictionary, actor: String, skill_id: String) -> Array:
	if actor not in TurnFlow.eligible_actors(table):
		return []
	var unit: Dictionary = table["units"][actor]
	var definition := Catalog.unit(unit["definition"])
	if skill_id not in [definition.skill_1, definition.skill_2, definition.defend, definition.ultimate]:
		return []
	var skill := Catalog.skill(skill_id)
	return targets(table, actor, skill) if _can_use(table, unit, skill) else []


static func targets(table: Dictionary, actor: String, skill: SkillDef) -> Array:
	var side: String = table["units"][actor]["side"]
	match skill.target:
		SkillDef.Target.SELF: return [actor]
		SkillDef.Target.ALLY: return TurnFlow.living(table, side)
		SkillDef.Target.OTHER_ALLY: return TurnFlow.living(table, side).filter(func(id): return id != actor)
	var opponents := TurnFlow.living(table, "enemy" if side == "ally" else "ally")
	if skill.target == SkillDef.Target.ALL_OPPONENTS:
		return [""] if not opponents.is_empty() else []
	return opponents


static func can_pay(unit: Dictionary, skill: SkillDef) -> bool:
	return skill != null and unit["energy"] >= skill.energy_cost and unit["charge"] >= skill.charge_cost


static func can_start(table: Dictionary, action: Dictionary) -> bool:
	var actor: Variant = action.get("actor")
	var skill_id: Variant = action.get("skill")
	var target: Variant = action.get("target")
	if not actor is String or not skill_id is String or not target is String:
		return false
	match action.get("kind"):
		"shot":
			return target in targets_for(table, actor, skill_id)
		"enemy":
			if table["phase"] != "enemy" or not table["offer"].is_empty():
				return false
			var order := Catalog.encounter(table["encounter"]).enemy_order
			var cursor: int = table["enemy_cursor"]
			if cursor >= order.size() or actor != "e:" + order[cursor]:
				return false
		"derived":
			if actor not in table["allies"] and actor not in table["enemies"]:
				return false
		_:
			return false
	if not TurnFlow.alive(table, actor):
		return false
	var skill := Catalog.skill(skill_id)
	return _can_use(table, table["units"][actor], skill) and target in targets(table, actor, skill)


static func run(table: Dictionary, facts: Array[Dictionary], queue: Array[Dictionary], action: Dictionary) -> void:
	var source: String = action["actor"]
	var target: String = action["target"]
	var kind: String = action["kind"]
	var skill := Catalog.skill(action["skill"])
	var actor: Dictionary = table["units"][source]
	facts.append({"kind": "shot", "source": source, "target": target, "skill": skill.id, "name": skill.display_name})
	if kind == "shot" and not skill.immediate:
		table["action_uses"][source] -= 1
		facts.append({"kind": "action_spent", "target": source, "remaining": table["action_uses"][source]})
	if skill.charge_cost > 0 or skill.energy_cost > 0:
		actor["charge"] -= skill.charge_cost
		Resources.change_energy(actor, -skill.energy_cost)
		Resources.record(facts, actor)
	var context := {"source": source, "target": target, "skill": skill.id, "action_kind": kind}
	Interpreter.dispatch("action_started", table, facts, queue, context)
	match skill.operation:
		SkillDef.Operation.BIND, SkillDef.Operation.RECOVER:
			Resources.change_energy(actor, skill.energy_gain)
			Resources.record(facts, actor)
			if skill.operation == SkillDef.Operation.BIND:
				Rules.bind(table, facts, source, target, skill.binding_rule)
		SkillDef.Operation.HEAL:
			var healed: Dictionary = table["units"][target]
			Resources.change_energy(healed, skill.energy_gain)
			healed["hp"] = mini(int(healed["max_hp"]), int(healed["hp"]) + skill.heal)
			facts.append({"kind": "heal", "source": source, "target": target, "hp": healed["hp"],
				"energy": healed["energy"], "charge": healed["charge"]})
		SkillDef.Operation.SWEEP, SkillDef.Operation.DAMAGE:
			_attack(table, facts, queue, source, target, skill)
	if kind == "enemy":
		var encounter := Catalog.encounter(table["encounter"])
		if actor["definition"] == encounter.timer_unit:
			var unit_def := Catalog.unit(actor["definition"])
			table["boss_timer"] = encounter.timer_turns if skill.id == unit_def.ultimate else maxi(0, int(table["boss_timer"]) - 1)
			facts.append({"kind": "boss_timer", "value": table["boss_timer"]})
		table["enemy_cursor"] += 1
	Interpreter.dispatch("action_finished", table, facts, queue, context)


static func _can_use(table: Dictionary, unit: Dictionary, skill: SkillDef) -> bool:
	if not can_pay(unit, skill):
		return false
	if skill.operation != SkillDef.Operation.BIND:
		return true
	var binding: Dictionary = unit["bindings"].get(skill.binding_rule, {})
	return unit["rules"].has(skill.binding_rule) and binding.get("round") != table["round"]


static func _attack(table: Dictionary, facts: Array[Dictionary], queue: Array[Dictionary], source: String, target: String, skill: SkillDef) -> void:
	var victim_side := "enemy" if table["units"][source]["side"] == "ally" else "ally"
	if skill.operation == SkillDef.Operation.SWEEP:
		for victim: String in TurnFlow.living(table, victim_side):
			if TurnFlow.alive(table, victim):
				HitFlow.run(table, facts, queue, source, victim, skill, 1)
		return
	for index in range(skill.hit_count):
		if not TurnFlow.alive(table, target):
			var remaining := TurnFlow.living(table, victim_side)
			if remaining.is_empty():
				break
			target = remaining[0]
		HitFlow.run(table, facts, queue, source, target, skill, index + 1)
