extends RefCounted
## @GenDomain: [40_Battle][Combat][Flow][Rev: 1] HitFlow resolves one contact from target selection through defeat
## @GenChain: [Action hit request] -> (lock target, confirm, calculate, apply and notify) -> [Changed units and ordered contact facts]
## @GenUnit: Return: Committed contact changes within the candidate
## @Invariant: Authority: Order of hit checkpoints | LegalPath: Re-read live state after pre-calculation rules | Never: Begin the next hit before this contact finishes

const Catalog := preload("res://100_Content/content_catalog.gd")
const SkillDef := preload("res://100_Content/skill_def.gd")
const Interpreter := preload("res://40_Battle/30_Resolution/20_Interpreter/RuleInterpreter.gd")
const Resources := preload("res://40_Battle/30_Resolution/30_Operations/ResourceOperations.gd")


static func run(table: Dictionary, facts: Array[Dictionary], queue: Array[Dictionary],
		source: String, target: String, skill: SkillDef, index: int) -> void:
	# 1. Build the request for this hit.
	var hit := {"source": source, "target": target, "original": target, "target_side": table["units"][target]["side"],
		"index": index, "redirected": false, "skill": skill.id,
		"flat_damage": skill.flat_damage, "power_percent": skill.power_percent, "pose_damage": skill.pose_damage}

	# 2. Resolve and lock the recipient.
	Interpreter.dispatch("before_hit_recipient_lock", table, facts, queue, hit)
	var recipient: String = hit["target"]
	facts.append({"kind": "target_resolved", "source": source, "target": recipient,
		"original": target, "guarded": hit["redirected"], "hit": index})

	# 3. Confirm the hit and allow changes to the calculation inputs.
	Interpreter.dispatch("hit_confirmed", table, facts, queue, hit)

	# 4. Read the current state and calculate pending damage before writing it.
	var actor: Dictionary = table["units"][source]
	var unit: Dictionary = table["units"][recipient]
	var base := int(hit["flat_damage"]) + roundi(float(Catalog.unit(actor["definition"]).power * int(hit["power_percent"])) / 100.0)
	var remaining_energy := maxi(0, int(unit["energy"]) - int(hit["pose_damage"]))
	var multiplier := 3 if remaining_energy == 0 else (2 if remaining_energy <= 20 else 1)
	var damage := floori(float(base * multiplier) / 3.0)
	var modifiers: Dictionary = unit["damage_modifiers"]
	var modifier_ids := modifiers.keys()
	modifier_ids.sort()
	for id in modifier_ids:
		var modifier: Dictionary = modifiers[id]
		if modifier["round"] == table["round"]:
			damage = floori(float(damage) * int(modifier["percent"]) / 100.0)
	hit["pending_damage"] = damage

	# 5. Allow rules to adjust the computed damage.
	hit["split_portions"] = {}
	Interpreter.dispatch("before_damage_apply", table, facts, queue, hit)

	# 6. Write the full damage distribution before any post-damage callback can observe it.
	var results: Array[Dictionary] = [_write_damage(table, facts, hit, recipient, hit["pending_damage"], hit["pose_damage"])]
	for other: String in hit["split_portions"]:
		results.append(_write_damage(table, facts, hit, other, hit["split_portions"][other], 0))

	# 7. Publish the actual applied damage to the rules.
	for result in results:
		Interpreter.dispatch("damage_applied", table, facts, queue, result)

	# 8. Close the hit by processing defeat before another hit begins.
	for result in results:
		if result["defeated"]:
			facts.append({"kind": "defeat", "source": source, "target": result["target"], "side": result["target_side"]})
			Interpreter.dispatch("unit_defeated", table, facts, queue,
				{"source": source, "target": result["target"], "target_side": result["target_side"]})


static func _write_damage(table: Dictionary, facts: Array[Dictionary], hit: Dictionary,
		recipient: String, damage: int, pose_damage: int) -> Dictionary:
	var unit: Dictionary = table["units"][recipient]
	var pose := -Resources.change_energy(unit, -pose_damage)
	var actual_damage := mini(int(unit["hp"]), damage)
	unit["hp"] -= actual_damage
	var defeated: bool = unit["hp"] == 0
	if defeated:
		table["action_uses"].erase(recipient)
	var is_split: bool = recipient != hit["target"]
	facts.append({"kind": "hit", "source": hit["source"], "target": recipient, "original": hit["original"],
		"hit": hit["index"], "damage": damage, "actual_damage": actual_damage, "pose": pose, "split": is_split,
		"hp": unit["hp"], "energy": unit["energy"], "charge": unit["charge"]})
	return {"source": hit["source"], "target": recipient, "original": hit["original"], "target_side": unit["side"],
		"index": hit["index"], "redirected": hit["redirected"], "skill": hit["skill"], "split": is_split,
		"damage": actual_damage, "pose": pose, "defeated": defeated}
