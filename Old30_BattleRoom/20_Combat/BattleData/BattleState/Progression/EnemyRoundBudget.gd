class_name BattleEnemyRoundBudget
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][State][Rev: 1] Publish and enforce each enemy's regular skill energy budget
## @GenChain: [Ally Round Prepare and enemy policy] -> (publish a limit for the next enemy Round and apply regular payments) -> [Action eligibility, committed HUD values and trace]
## @GenUnit: Return: Published limits and spent amounts | SafeOverflow: Reject costs beyond the active Round budget
## @Invariant: Authority: Regular enemy energy spent in one faction Round | LegalPath: Publish at ally Prepare and spend at accepted enemy payment | Never: Charge ultimates or derived actions against the budget


static func publish(run: BattleCandidate, stage: String) -> void:
	var table := run.table
	assert(BattleRoundState.is_ally_round(table))
	var round_id := BattleRoundState.id_for(table, int(table["round"]) + 1)
	for actor: String in BattleFormation.living(table, "enemy"):
		var unit: Dictionary = table["units"][actor]
		var policy := run.catalog.unit(unit["definition"]).enemy_policy
		var limit := policy.regular_energy_budget if policy != null else 0
		var budget := {"round_id": round_id, "limit": limit, "spent": 0}
		unit["enemy_round_budget"] = budget
		run.record(stage, "enemy_budget_published", budget.merged({"actor": actor}))


static func payment_error(table: Dictionary, unit: Dictionary, cost: int) -> String:
	var budget: Dictionary = unit.get("enemy_round_budget", {})
	if budget.get("round_id", "") != table["round_id"]:
		return "enemy_budget_unavailable"
	if cost > int(budget["limit"]) - int(budget["spent"]):
		return "enemy_budget_exceeded"
	return ""


static func spend(run: BattleCandidate, action: Ctx_ActionInstance, actual_cost: int, stage: String) -> void:
	if action.kind != "enemy":
		return
	var unit: Dictionary = run.table["units"][action.actor]
	assert(actual_cost >= 0 and payment_error(run.table, unit, actual_cost).is_empty())
	var budget: Dictionary = unit["enemy_round_budget"]
	var before: int = budget["spent"]
	budget["spent"] = before + actual_cost
	run.record(stage, "enemy_budget_spent", budget.merged({
		"actor": action.actor, "actual_cost": actual_cost, "spent_before": before,
	}))
