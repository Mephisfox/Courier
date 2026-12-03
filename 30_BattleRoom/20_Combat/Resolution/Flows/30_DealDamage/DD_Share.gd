class_name DD_Share
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][DamageAllocation][Rev: 1] Carry one recipient’s fixed allocation across resource and life settlement
## @GenChain: [Accepted protection and direct quota] -> (assign deterministic integer portions) -> [Energy and life inputs]
## @GenUnit: Return: Recipient identity, allocation provenance and two base amounts
## @Invariant: Authority: Allocation result | LegalPath: Finish rounding before handing shares to the flow | Never: Store later writes or a pending life formula

const EVENT_FIELDS := ["share_id", "recipient", "recipient_side", "guard_share", "power_holder", "power_source", "share_power_instance_id",
	"power_definition", "share_operation_source", "request_percent", "allocation_percent",
	"base_damage", "base_pose_damage"]
const RESULT_FIELDS := ["actual_damage", "actual_pose_damage", "defeated"]

var id: String
var recipient: String
var recipient_side: String
var guard_contribution: Dictionary
var weight: int
var denominator: int
var base_damage := 0
var base_pose_damage := 0
func _init(identity: String, target: String, side: String, contribution: Dictionary, ratio_weight: int, ratio_total: int) -> void:
	id = identity
	recipient = target
	recipient_side = side
	guard_contribution = contribution
	weight = ratio_weight
	denominator = ratio_total


func fields() -> Dictionary:
	var guard_share := not guard_contribution.is_empty()
	return {"share_id": id, "recipient": recipient, "recipient_side": recipient_side, "guard_share": guard_share,
		"power_holder": guard_contribution.get("holder", ""), "power_source": guard_contribution.get("power_source", ""),
		"share_power_instance_id": guard_contribution.get("power_instance_id", ""), "power_definition": guard_contribution.get("power_definition", ""),
		"share_operation_source": guard_contribution.get("share_operation_source", {}),
		"request_percent": guard_contribution.get("value", weight),
		"allocation_percent": 100.0 * weight / denominator,
		"base_damage": base_damage, "base_pose_damage": base_pose_damage}


func energy_delta() -> int:
	return -base_pose_damage


func correlation(damage: DD_HitIdentity) -> Dictionary:
	return damage.request_fields().merged(fields())
