class_name Hook_DamageAllocation
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][AllocationOpening][Rev: 1] Read protection offers on the requested unit and admit eligible providers
## @GenChain: [Contact and bound target] -> (resolve provider, admit and correlate offers) -> [Allocation inputs]
## @GenUnit: Return: Offers and accepted percentages in attachment order
## @Invariant: Authority: Admission at the protection opening | LegalPath: Read current formation and preserve instance identities | Never: Spend any offer

static var OPENING: Dictionary = {
	"event": "damage_allocation", "target": "power.source", "combine": "share",
	"operations": {"share_damage": {"implementation": OpOffer_ShareDamage, "spending": ["none", "adopted"]}},
}


static func read(run: BattleCandidate, damage: DD_HitIdentity) -> Dictionary:
	var table := run.table
	var accepted: Array[Dictionary] = []
	var percent_total := 0
	var next_share_index := 2
	var offers: Array[Dictionary] = []
	if damage.request.confirms_hit:
		offers = Ctx_ReadPowerContributions.at_opening(run, damage.request.requested_target, damage.action_id, OPENING)
	for contribution in offers:
		var share_id := "%s/share/%d" % [damage.id, next_share_index]
		next_share_index += 1
		var origin := _contribution_source(contribution, damage.id, share_id)
		var reads := {}
		var reason := _provider_error(table, damage.requested_target_side, contribution, reads)
		if not reason.is_empty():
			run.record(OPENING.event, "damage_share_rejected", damage.request_fields().merged({
				"reason": reason, "share_id": share_id, "recipient": contribution["power_source"],
				"share_operation_source": origin, "contribution": contribution, "reads": reads}))
			continue
		percent_total += int(contribution["value"])
		accepted.append(contribution.merged({"share_id": share_id, "share_operation_source": origin,
			"eligibility_reads": reads}))
	return {"offers": offers, "accepted": accepted, "percent_total": percent_total}


static func _contribution_source(contribution: Dictionary, damage_id: String, share_id: String) -> Dictionary:
	return {"kind": "power_contribution", "operation": contribution.operation, "damage_id": damage_id,
		"share_id": share_id, "power_id": contribution["power_definition"],
		"power_instance_id": contribution["power_instance_id"], "power_source": contribution["power_source"],
		"power_key": contribution["power_key"], "holder": contribution["holder"]}


static func _provider_error(table: Dictionary, target_side: String,
		contribution: Dictionary, reads: Dictionary) -> String:
	var provider: String = contribution["power_source"]
	if provider == contribution["holder"]:
		return "self_guard"
	var target: Dictionary = table["units"].get(provider, {})
	return BattleFormation.target_error(table, target_side, provider, target, reads).replace("target_", "provider_")
