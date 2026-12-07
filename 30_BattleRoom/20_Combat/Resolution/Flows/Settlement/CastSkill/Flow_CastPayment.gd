class_name Flow_CastPayment
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][SkillUse][Rev: 2] Check whether the accepted resource costs can be written and account for actual payment
## @GenChain: [Active action and accepted costs] -> (retain the action, skill and initial resources) -> [Payment operands and causal receipt]
## @GenUnit: Return: Payment details scoped to one cast | SafeOverflow: Missing skill or accepted payment fails the candidate
## @Invariant: Authority: Accepted payment operands and budget accounting | LegalPath: Use actual energy paid | Never: Reprice the action

var action: Ctx_ActionInstance
var skill: BattleSkill
var energy_delta: int
var before: Dictionary


static func quote(unit: Dictionary, skill_definition: BattleSkill) -> Dictionary:
	var costs := {"energy": skill_definition.energy_cost}
	if skill_definition.power_cost != null:
		var key := BattlePowerInstance.key(skill_definition.power_cost, unit.id, unit.id)
		var instance: Dictionary = unit.powers.get(key, {})
		costs["power_cost"] = skill_definition.power_cost.id
		costs["power_key"] = key
		costs["power_instance_id"] = instance.get("instance_id", "") if instance.get("source") == unit.id else ""
	return costs


static func resource_error(unit: Dictionary, costs: Dictionary) -> String:
	if unit.energy < costs.energy:
		return "not_enough_resources"
	if costs.has("power_cost"):
		var instance: Dictionary = unit.powers.get(costs.get("power_key", ""), {})
		if instance.get("holder") != unit.id or instance.get("source") != unit.id \
				or instance.get("definition") != costs.power_cost or instance.get("instance_id") != costs.get("power_instance_id", ""):
			return "missing_power_cost"
	return ""


static func read(run: BattleCandidate) -> Flow_CastPayment:
	var active_action := run.action
	if active_action == null or not active_action.payment.has("energy"):
		run.failure = "施放缺少已复核的支付与目标"
		return null
	var skill_definition := run.catalog.skill(active_action.skill)
	if skill_definition == null:
		run.failure = "施放的技能定义不存在"
		return null
	if skill_definition.power_cost != null and active_action.payment.get("power_cost") != skill_definition.power_cost.id:
		run.failure = "missing_power_cost"
		return null
	var payment := Flow_CastPayment.new()
	payment.action = active_action
	payment.skill = skill_definition
	payment.energy_delta = -int(active_action.payment.energy)
	var actor: Dictionary = run.table.units[active_action.actor]
	payment.before = {"energy": actor.energy, "charge": actor.charge}
	return payment


func book(run: BattleCandidate, actual: EC_ActualChange) -> void:
	BattleEnemyRoundBudget.spend(run, action, -actual.actual, "action_start")
