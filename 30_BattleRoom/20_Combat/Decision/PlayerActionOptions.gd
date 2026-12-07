class_name BattlePlayerActionOptions
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][PlayerActionOptions][Rev: 7] Publish skills for the acting unit and independent charge entry requests
## @GenChain: [Published window, eligible turns and pending reservations] -> (match equipped slots to the window and read costs and targets) -> [Skill choices and finish affordance by actor]
## @GenUnit: Return: Detached options, including prices for unavailable skills
## @Invariant: Authority: Option data attached to a publication | LegalPath: Read once when publishing a player window | Never: Admit a submitted action

static func read(table: Dictionary, window: BattleWindow, catalog: BattleCatalog,
		eligibility: SkillActionValidator) -> Dictionary:
	var options := {}
	if not window.allows_insertions:
		return options
	for actor: String in BattleFormation.living(table, "ally"):
		var own_turn := window.kind == "action" and window.side == "ally" and actor in window.actors
		var can_insert := BattleInsertionState.can_request_charge_turn(table, actor)
		if not own_turn and not can_insert:
			continue
		var choices := {"can_insert": can_insert}
		if own_turn:
			var inserted := window.turn_kind == BattleTurnState.INSERTED
			choices["mode"] = BattleTurnState.INSERTED if inserted else BattleTurnState.REGULAR
			choices["end_turn"] = not inserted and BattleTurnState.can_end(table, actor, catalog)
			var equipped := eligibility.equipped_options(table, actor, inserted)
			for slot: String in equipped:
				var option: Dictionary = equipped[slot]
				var skill: BattleSkill = option.skill
				choices[slot] = {"skill_id": skill.id, "target_mode": skill.target_rule, "targets": option.targets,
					"energy_cost": option.energy_cost, "tooltip": skill.tooltip(option.energy_cost)}
		options[actor] = choices
	return options
