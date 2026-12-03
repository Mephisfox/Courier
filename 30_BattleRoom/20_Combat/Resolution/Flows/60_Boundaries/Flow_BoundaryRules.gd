class_name Flow_BoundaryRules
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Boundaries][Rev: 1] Select clock participants and automatic recovery for one observed boundary
## @GenChain: [Observed handoff and current seats] -> (capture due powers, select recovery) -> [Boundary manager]
## @GenUnit: Return: Due mounts or selected recovery subject
## @Invariant: Authority: Boundary eligibility | LegalPath: Observe the current candidate at each declared point | Never: Execute another domain


const STAGE := "battle_preparation"


static func record_participants(context: BattleCandidate) -> void:
	var table := context.table
	var participants := {}
	for id in table["units"]:
		var unit: Dictionary = table["units"][id]
		var participant := {"hp": unit["hp"], "max_hp": unit["max_hp"], "energy": unit["energy"],
			"max_energy": unit["max_energy"], "energy_unit": unit["energy_unit"], "charge": unit["charge"]}
		participants[id] = participant
	context.record(STAGE, "participants", {"allies": table["allies"], "enemies": table["enemies"],
		"reserve": table["reserve"], "units": participants})


static func opening_values(run: BattleCandidate) -> Array[BD_OpeningValues]:
	var adjustments: Array[BD_OpeningValues] = []
	var rows: Dictionary = run.table.modifiers.get("units", {})
	for id: String in rows:
		adjustments.append(BD_OpeningValues.new("a:" + id, rows[id]))
	return adjustments


static func record_opening_values(run: BattleCandidate, values: BD_OpeningValues,
		energy: EC_EnergyWrite, charge: EC_ChargeChange) -> void:
	run.add_resource_fact(run.table.units[values.recipient], STAGE)
	run.record(STAGE, "opening_modifier", {"target": values.recipient, "requested": values.authored,
		"before": {"energy": energy.before, "charge": charge.before},
		"after": {"energy": energy.after, "charge": charge.after}})


static func on_allied_round(run: BattleCandidate, boundary: BD_Boundary) -> BD_Boundary:
	if boundary.fields.side != "ally":
		return null
	return BD_Boundary.cycle_started(run.table.round, BattleRoundState.cycle(run.table), boundary.fields.opening)


static func publish_budget(run: BattleCandidate, boundary: BD_Boundary) -> void:
	if boundary.fields.side == "ally":
		BattleEnemyRoundBudget.publish(run, "round_preparation")


static func regular_actor(boundary: BD_Boundary) -> Array:
	if boundary.fields.turn_kind == BattleTurnState.REGULAR:
		return [boundary.fields.actor]
	return []


static func faction_members(run: BattleCandidate, boundary: BD_Boundary) -> Array:
	return run.table.units.keys().filter(func(id): return run.table.units[id].side == boundary.fields.side)


static func all_members(run: BattleCandidate) -> Array:
	return run.table.units.keys()


static func recovery_amount(run: BattleCandidate, boundary: BD_Boundary) -> int:
	var actor: String = boundary.fields.actor
	if boundary.fields.turn_kind != BattleTurnState.REGULAR or not BattleUnitState.alive(run.table, actor) or not BattleFormation.seated(run.table, actor):
		return 0
	return run.table.units[actor].energy_unit


static func record_recovery(run: BattleCandidate, boundary: BD_Boundary, change: EC_ActualChange) -> void:
	run.record("turn_end", "turn_energy_recovery", {"target": boundary.fields.actor, "energy_write": change.fields()})
