class_name Resolve_DamageAllocation
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Allocation][Rev: 1] Split both channels using the same accepted weights
## @GenChain: [Attack result and protection weights] -> (round each channel in seat order) -> [Fixed shares]
## @GenUnit: Return: One allocation per accepted recipient and the direct target
## @Invariant: Authority: Integer allocation | LegalPath: Distribute remainders by weight, seat and share order | Never: Change the total damage

static func split(run: BattleCandidate, damage: DD_HitIdentity, attack: DD_Attack, admission: Dictionary) -> Array[DD_Share]:
	var shares: Array[DD_Share] = []
	var seats: Array = run.table.allies + run.table.enemies
	var denominator := maxi(admission.percent_total, 100)
	_add_share(shares, damage, damage.request.requested_target, {}, denominator - int(admission.percent_total), denominator)
	for contribution: Dictionary in admission.accepted:
		_add_share(shares, damage, contribution["power_source"], contribution, contribution["value"], denominator)
	_allocate_channel(shares, attack.amount, seats, false)
	_allocate_channel(shares, damage.request.pose_damage, seats, true)
	if damage.request.confirms_hit:
		run.record("damage_allocation", "damage_allocation_base", damage.request_fields().merged(attack.fields()).merged({
			"base_damage": attack.amount, "base_pose_damage": damage.request.pose_damage,
			"requested_total_percent": admission.percent_total, "normalization_denominator": denominator, "guard_contributions": admission.offers}))
	for share in shares:
		var details := damage.request_fields().merged(share.fields())
		if not share.guard_contribution.is_empty():
			details["eligibility_reads"] = share.guard_contribution["eligibility_reads"]

		if damage.request.confirms_hit:
			run.record("damage_allocation", "damage_share_allocated", details)
	return shares


static func _add_share(shares: Array[DD_Share], damage: DD_HitIdentity, recipient: String, contribution: Dictionary, weight: int, total: int) -> void:
	var id: String = contribution.get("share_id", "%s/share/1" % damage.id)
	shares.append(DD_Share.new(id, recipient, damage.requested_target_side, contribution, weight, total))


static func _allocate_channel(shares: Array[DD_Share], amount: int, seats: Array, pose: bool) -> void:
	var ranking: Array[Dictionary] = []
	var assigned := 0
	for index in shares.size():
		var share := shares[index]
		var units := amount * share.weight
		@warning_ignore("integer_division")
		var portion := units / share.denominator
		assigned += portion
		ranking.append({"index": index, "portion": portion, "remainder": units % share.denominator,
			"seat": seats.find(share.recipient)})
	ranking.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["remainder"] != b["remainder"]:
			return a["remainder"] > b["remainder"]
		if a["seat"] != b["seat"]:
			return a["seat"] < b["seat"]
		return a["index"] < b["index"])
	for index in ranking.size():
		var share := shares[ranking[index]["index"]]
		var value: int = ranking[index]["portion"] + int(index < amount - assigned)
		if pose:
			share.base_pose_damage = value
		else:
			share.base_damage = value
