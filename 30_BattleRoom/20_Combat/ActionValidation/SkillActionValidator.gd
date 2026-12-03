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


func skill_for(table: Dictionary, actor: String, slot: String) -> BattleSkill:
	if not table["units"].has(actor):
		return null
	var definition := _catalog.unit(table["units"][actor]["definition"])
	return definition.equipped_skill(slot)


func skill_options(table: Dictionary, actor: String, skill: BattleSkill, regular_enemy: bool = false) -> Dictionary:
	if skill == null:
		return {"targets": []}
	var unit: Dictionary = table["units"][actor]
	var payment := _payment(skill)
	var available := _payment_error(table, unit, payment, regular_enemy).is_empty()
	return {"targets": _targets(table, actor, skill) if available else [], "energy_cost": payment["energy"]}


func check_start(table: Dictionary, action: Ctx_ActionInstance) -> Dictionary:
	if not action.valid_fields or action.kind not in ["shot", "enemy", "ultimate", "derived"]:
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
	if action.kind != "derived" and definition.equipped_skill(skill.slot()) != skill:
		return {"error": "skill_not_equipped"}
	if (action.kind == "ultimate") != skill.is_ultimate():
		return {"error": "wrong_skill_route"}
	if skill.uses_counter():
		var counter: Dictionary = unit.get("ultimate_counter", {})
		if counter.get("remaining", -1) != 0 or counter.get("skill") != skill.id or action.counter_source.is_empty() \
				or counter.ready_source != action.counter_source:
			return {"error": "counter_not_ready"}
	elif not action.counter_source.is_empty():
		return {"error": "wrong_skill_route"}
	var payment := _payment(skill)
	var payment_error := _payment_error(table, unit, payment, action.kind == "enemy", action.powers)
	if not payment_error.is_empty():
		return {"error": payment_error, "payment": payment}
	var targets := _targets(table, actor, skill)
	if action.selected_target in targets:
		return {"error": "", "payment": payment}
	return {"error": "target_ineligible", "payment": payment}


func _payment(skill: BattleSkill) -> Dictionary:
	return {"energy": skill.energy_cost, "charge": skill.charge_cost}


func _payment_error(table: Dictionary, unit: Dictionary, payment: Dictionary, regular_enemy: bool,
		action_powers: Dictionary = {}) -> String:
	var error := Flow_CastPayment.resource_error(_catalog, table, unit.id, payment, action_powers)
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
