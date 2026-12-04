class_name Flow_PowerLifecycle
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Flow][Rev: 1] Bind starting attachments and publish departed instances
## @GenChain: [Opening catalog or completed clock write] -> (bind initial mounts or record exact departure) -> [Starting operands or expiry fact]
## @GenUnit: Return: Initial Power requests or published expiry
## @Invariant: Authority: Startup operands and expiry fact fields | LegalPath: Use the current loadout at opening and detached instance at expiry | Never: Open an expiry response

static var CONTRACT: Dictionary:
	get:
		return {
			"event": "power_expired", "stage": "power_expiry", "delivery_unit": "expired_instance", "target_field": "target",
			"detached_participant": "before", "scopes": ["expired_instance"], "spending": ["none"],
			"fields": ["source", "target", "clock", "power_key", "power_instance_id"],
			"identities": {"required": []},
			"operations": {"change_energy": OpEffect_ChangeEnergy, "restore_health": OpEffect_RestoreHealth, "deal_damage": OpEffect_DealDamage, "apply_power": OpEffect_ApplyPower, "request_action": OpEffect_RequestAction, "request_turn": OpEffect_RequestTurn},
		}


static func mounts(run: BattleCandidate) -> Array[PL_StartingPower]:
	var prepared: Array[PL_StartingPower] = []
	for unit: Dictionary in run.table.units.values():
		var definition := run.catalog.unit(unit.definition)
		for power_id: String in definition.starting_powers:
			prepared.append(PL_StartingPower.new(unit.id, run.catalog.power(power_id)))
	return prepared


static func record_initial(run: BattleCandidate, mount: PL_StartingPower, receipt: PL_Application) -> void:
	run.record("battle_preparation", "starting_power_attached", {"holder": mount.holder, "power": receipt.fields()})


static func publish(run: BattleCandidate, departure: PL_Departure) -> PR_PublishedFact:
	return Ctx_FactRecorder.publish(run, CONTRACT, departure.fields())
