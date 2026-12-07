class_name SkillActionValidator
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][ActionValidation][Rev: 19] Validate the skill route, payable cost, readiness and selected target
## @GenChain: [Selected actor, skill, source and target] -> (check eligibility against the current field) -> [Accepted payment or rejection]
## @GenUnit: Return: Uncommitted action options or one validation result
## @Invariant: Authority: Legal skill, readiness, payment and primary target | LegalPath: Read the candidate before payment | Never: Change the primary target of a request

const STAGE := "action_validation"

var _catalog: BattleCatalog


func _init(catalog: BattleCatalog) -> void:
	_catalog = catalog


func equipped_options(table: Dictionary, actor: String, inserted: bool) -> Dictionary:
	var definition := _catalog.unit(table["units"][actor]["definition"])
	var choices := {}
	for skill: BattleSkill in definition.skills:
		var option := skill_options(table, actor, skill)
		if not inserted and not BattleTurnState.can_choose(table, actor, skill):
			option.targets = []
			option.reason = "skill_unavailable_in_turn"
		option["skill"] = skill
		choices[skill.slot()] = option
	return choices


func skill_options(table: Dictionary, actor: String, skill: BattleSkill, regular_enemy: bool = false) -> Dictionary:
	if skill == null:
		return {"targets": [], "energy_cost": 0, "reason": "unknown_skill"}
	var unit: Dictionary = table["units"][actor]
	var payment := Flow_CastPayment.quote(unit, skill)
	var reason := _payment_error(table, unit, payment, regular_enemy)
	var targets := _targets(table, actor, skill) if reason.is_empty() else []
	if targets.is_empty() and reason.is_empty():
		reason = "target_ineligible"
	return {"targets": targets, "energy_cost": payment.energy, "reason": reason}


func check_start(table: Dictionary, action: Ctx_ActionInstance) -> Dictionary:
	if not action.valid_fields or action.kind not in ["shot", "enemy", "insertion", "derived"]:
		return {"error": "invalid_fields"}
	var actor := action.actor
	if not BattleFormation.seated(table, actor):
		return {"error": "actor_off_field"}
	if not BattleUnitState.alive(table, actor):
		return {"error": "actor_defeated"}
	var unit: Dictionary = table["units"][actor]
	var definition := _catalog.unit(unit["definition"])
	var skill := _catalog.skill(action.skill)
	if skill == null:
		return {"error": "unknown_skill"}
	if action.kind == "insertion":
		var turn := BattleTurnState.active(table)
		if turn.get("kind") != BattleTurnState.INSERTED or turn.status != BattleTurnState.OPEN \
				or turn.actor != actor or turn.id != action.turn_id or action.request_id.is_empty() \
				or turn.get("request_id") != action.request_id or turn.get("counter_source", {}) != action.counter_source:
			return {"error": "wrong_insertion_turn"}
	if not action.counter_source.is_empty():
		if action.kind != "insertion" or definition.counter_skill != skill:
			return {"error": "wrong_counter_skill"}
	elif action.kind == "derived" and skill.is_ultimate():
		return {"error": "wrong_skill_route"}
	elif action.kind != "derived" and definition.equipped_skill(skill.slot()) != skill:
		return {"error": "skill_not_equipped"}
	var payment := Flow_CastPayment.quote(unit, skill)
	var payment_error := _payment_error(table, unit, payment, action.kind == "enemy")
	if not payment_error.is_empty():
		return {"error": payment_error, "payment": payment}
	var targets := _targets(table, actor, skill)
	if action.selected_target in targets:
		return {"error": "", "payment": payment}
	return {"error": "target_ineligible", "payment": payment}


func _payment_error(table: Dictionary, unit: Dictionary, payment: Dictionary, regular_enemy: bool) -> String:
	var error := Flow_CastPayment.resource_error(unit, payment)
	if not error.is_empty():
		return error
	return BattleEnemyRoundBudget.payment_error(table, unit, payment["energy"]) if regular_enemy else ""


func _targets(table: Dictionary, actor: String, skill: BattleSkill) -> Array:
	var side: String = table["units"][actor]["side"]
	match skill.target_rule:
		BattleSkill.Target.SELF: return [actor]
		BattleSkill.Target.ALLY: return BattleFormation.living(table, side)
		BattleSkill.Target.OTHER_ALLY: return BattleFormation.living(table, side).filter(func(id): return id != actor)
	return BattleFormation.opponents(table, actor)
