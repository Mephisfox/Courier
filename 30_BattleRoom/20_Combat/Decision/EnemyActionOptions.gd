class_name BattleEnemyActionOptions
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][EnemyActionOptions][Rev: 5] Read regular skill options within the enemy budget
## @GenChain: [Current turns, encounter and enemy policy] -> (filter by slot and Turn, then query targets, payment and budget) -> [Legal ordinary choices]
## @GenUnit: Return: Skill and target choices or an empty group
## @Invariant: Authority: Enemy menu availability | LegalPath: Reuse action eligibility for costs and targets | Never: Choose a target or consume RNG

var _catalog: BattleCatalog
var _eligibility: SkillActionValidator


func _init(catalog: BattleCatalog, eligibility: SkillActionValidator) -> void:
	_catalog = catalog
	_eligibility = eligibility


func has_legal_action(table: Dictionary, actor: String) -> bool:
	return not legal_choices(table, actor).is_empty()


func legal_choices(table: Dictionary, actor: String) -> Array[Dictionary]:
	var unit: Dictionary = table["units"][actor]
	var definition := _catalog.unit(unit["definition"])
	var choices: Array[Dictionary] = []
	var regular_slots: Array[String] = ["skill_1"]
	if definition.enemy_policy != null:
		regular_slots = definition.enemy_policy.skill_order
	for slot in regular_slots:
		var skill := definition.equipped_skill(slot)
		if skill == null or skill.is_ultimate() or not BattleTurnState.can_choose(table, actor, skill):
			continue
		var reason := "default_skill" if slot == "skill_1" else "regular_skill_available"
		var option := _eligibility.skill_options(table, actor, skill, true)
		if not option.targets.is_empty():
			choices.append({"skill": skill, "reason": reason, "targets": option.targets})
	return choices
