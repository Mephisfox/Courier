class_name Flow_DamageSettlement
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][DamageFlow][Rev: 1] Bind one hit and select its payable allocations and adopted uses
## @GenChain: [Request and current formation] -> (admit, bind origin, select real shares and Power costs) -> [Inputs to hit settlement]
## @GenUnit: Return: Admitted identity, participating shares and exact costs
## @Invariant: Authority: Participation and lifetime of one hit | LegalPath: Restore the parent identity on every return | Never: Execute another domain

static func begin(run: BattleCandidate, request: DD_Request) -> DD_HitIdentity:
	if request == null:
		run.failure = "伤害结算缺少单笔伤害请求"
		return null
	var target: Dictionary = run.table["units"].get(request.requested_target, {})
	var source_known: bool = request.source.is_empty() or run.table["units"].has(request.source)
	if not source_known or not BattleFormation.seated(run.table, request.requested_target) \
			or target.get("hp", 0) <= 0 or request.power_percent < 0 or request.pose_damage < 0:
		run.record("damage_request", "damage_request_skipped", request.fields())
		return null
	var damage := DD_HitIdentity.new(request, target["side"])
	if request.request_id.is_empty():
		damage.deferred_request_id = run.current_request_id()
		damage.deferred_request_source = run.current_request_source()
	else:
		damage.deferred_request_id = request.request_id
		damage.deferred_request_source = request.operation_source
	damage.action_id = run.current_action_id()
	if run.action != null:
		damage.caster = run.action.actor
		damage.caster_side = run.table["units"][damage.caster]["side"]
	run.begin_damage(damage)
	run.record("damage_request", "damage_requested", damage.request_fields())
	return damage


static func finish(run: BattleCandidate, damage: DD_HitIdentity) -> String:
	run.end_damage()
	return damage.id if run.failure.is_empty() else ""

static func covered(shares: Array[DD_Share]) -> Array[DD_Share]:
	var covered_shares: Array[DD_Share] = []
	for share in shares:
		if not share.guard_contribution.is_empty():
			covered_shares.append(share)
	return covered_shares

static func participating(shares: Array[DD_Share]) -> Array[DD_Share]:
	var participants: Array[DD_Share] = []
	for share in shares:
		if share.weight > 0:
			participants.append(share)
	return participants

static func substitutions(losses: Array[DD_ShareResult]) -> Array[DD_ShareResult]:
	var adopted: Array[DD_ShareResult] = []
	for loss in losses:
		if not loss.survival.is_empty():
			adopted.append(loss)
	return adopted

static func adopted_uses(losses: Array[DD_ShareResult], attack: DD_Attack) -> Array[Dictionary]:
	var uses: Array[Dictionary] = []
	var seen := {}
	for loss in losses:
		_include_uses(loss.uses, seen, uses)
	_include_uses(attack.adopted, seen, uses)
	return uses

static func _include_uses(reads: Array[Dictionary], seen: Dictionary, uses: Array[Dictionary]) -> void:
	for read in reads:
		var id: String = read.power_instance_id
		if read.power_ownership == "unit" and not seen.has(id):
			seen[id] = true
			uses.append(read)

class EnergyPass:
	var _receipts: Dictionary[DD_Share, EC_ActualChange] = {}
	var _after_all: Dictionary[String, int] = {}

	func accept(run: BattleCandidate, damage: DD_HitIdentity, share: DD_Share, change: EC_ActualChange) -> bool:
		if change == null or change.recipient != share.recipient or _receipts.has(share):
			run.failure = "伤害份额 %s 的精力回执缺失、错配或重复" % share.id
			return false
		_receipts[share] = change
		_after_all[share.recipient] = change.energy_after
		if share.base_pose_damage > 0:
			var fields := change.fields()
			run.record("energy_damage_applied", "energy_damage_written", damage.request_fields().merged(share.fields()).merged({
				"before": fields.before, "after": fields.after, "energy_write": fields, "actual_pose_damage": -change.actual}))
		return true

	func complete(run: BattleCandidate, participants: Array[DD_Share]) -> Array[DD_PaidShare]:
		var paid: Array[DD_PaidShare] = []
		for share in participants:
			var receipt: EC_ActualChange = _receipts.get(share)
			if receipt == null:
				run.failure = "伤害份额 %s 尚未结清精力" % share.id
				return []
			paid.append(DD_PaidShare.new(share, receipt, _after_all[share.recipient]))
		return paid
