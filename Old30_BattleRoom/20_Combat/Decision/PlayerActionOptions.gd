class_name BattlePlayerActionOptions
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][PlayerActionOptions][Rev: 4] Publish ordinary choices and player-triggered ultimate reservations
## @GenChain: [Published window, eligible turns and pending reservations] -> (match equipped slots to the window and read costs and targets) -> [Skill choices and finish affordance by actor]
## @GenUnit: Return: Detached options, including prices for unavailable skills
## @Invariant: Authority: Option data attached to a publication | LegalPath: Read once when publishing a player window | Never: Admit a submitted action

static func read(table: Dictionary, window: BattleWindow, catalog: BattleCatalog,
		eligibility: SkillActionValidator) -> Dictionary:
	var options := {}
	if not window.allows_insertions:
		return options
	for actor: String in BattleFormation.living(table, "ally"):
		var slots := {}
		var own_turn := window.kind == "action" and window.side == "ally" and actor in window.actors
		for slot: String in BattleSkill.SLOTS:
			var skill := eligibility.skill_for(table, actor, slot)
			if skill == null:
				continue
			if skill.is_ultimate():
				if skill.uses_counter():
					continue
				slots[slot] = _read_slot(table, actor, skill, eligibility, not BattleInsertionState.insertion_reserved(table, "ultimate", actor))
			elif own_turn:
				slots[slot] = _read_slot(table, actor, skill, eligibility, BattleTurnState.can_choose(table, actor, skill))
		if own_turn:
			slots["end_turn"] = BattleTurnState.can_end(table, actor, catalog)
		if not slots.is_empty():
			options[actor] = slots
	return options


static func _read_slot(table: Dictionary, actor: String, skill: BattleSkill,
		eligibility: SkillActionValidator, allowed: bool) -> Dictionary:
	var preview := eligibility.skill_options(table, actor, skill)
	var energy_cost: int = preview["energy_cost"]
	return {"skill_id": skill.id, "target_mode": skill.target_rule, "targets": preview["targets"] if allowed else [],
		"energy_cost": energy_cost, "tooltip": skill.tooltip(energy_cost)}
