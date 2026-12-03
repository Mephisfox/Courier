class_name Flow_CastPayment
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][SkillUse][Rev: 2] Check whether the accepted resource costs can be written and account for actual payment
## @GenChain: [Active action and accepted costs] -> (retain the action, skill and initial resources) -> [Payment operands and causal receipt]
## @GenUnit: Return: Payment details scoped to one cast | SafeOverflow: Missing skill or accepted payment fails the candidate
## @Invariant: Authority: Accepted payment operands and budget accounting | LegalPath: Use actual energy paid | Never: Reprice the action

var action: Ctx_ActionInstance
var skill: BattleSkill
var charge_delta: int
var energy_delta: int
var before: Dictionary


static func resource_error(catalog: BattleCatalog, table: Dictionary, actor: String, costs: Dictionary,
		action_powers: Dictionary = {}) -> String:
	if costs.energy > 0 and OpOffer_NullifyOp.denies_energy(catalog, table, actor, action_powers):
		return "energy_payment_nullified"
	var unit: Dictionary = table.units[actor]
	return "not_enough_resources" if unit.energy < costs.energy or unit.charge < costs.charge else ""


static func read(run: BattleCandidate) -> Flow_CastPayment:
	var active_action := run.action
	if active_action == null or not active_action.payment.has("charge") or not active_action.payment.has("energy"):
		run.failure = "施放缺少已复核的支付与目标"
		return null
	var skill_definition := run.catalog.skill(active_action.skill)
	if skill_definition == null:
		run.failure = "施放的技能定义不存在"
		return null
	var payment := Flow_CastPayment.new()
	payment.action = active_action
	payment.skill = skill_definition
	payment.charge_delta = -int(active_action.payment.charge)
	payment.energy_delta = -int(active_action.payment.energy)
	var actor: Dictionary = run.table.units[active_action.actor]
	payment.before = {"energy": actor.energy, "charge": actor.charge}
	return payment


func pays_charge() -> bool:
	return charge_delta < 0


func book(run: BattleCandidate, actual: EC_ActualChange) -> void:
	BattleEnemyRoundBudget.spend(run, action, -actual.actual, "action_start")
