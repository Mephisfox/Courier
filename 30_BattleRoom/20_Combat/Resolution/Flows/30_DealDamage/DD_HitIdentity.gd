class_name DD_HitIdentity
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][DamageIdentity][Rev: 1] Bind the single hit to its action and original selection
## @GenChain: [Admitted request] -> (bind recipient side, caster and cause on entry) -> [Shared causal identity through nested hit settlement]
## @GenUnit: Return: One identity with original operands
## @Invariant: Authority: Identity of this hit | LegalPath: Push while settling, restore caller on return | Never: Store formula or write receipts on the candidate damage stack

const REQUEST_FIELDS := ["source", "caster", "caster_side", "selected_target", "requested_target", "requested_target_side",
	"index", "skill", "damage_id", "confirms_hit", "request_operation_source", "power_percent", "pose_damage", "request_id"]

var id: String
var request: DD_Request
var deferred_request_id: String
var deferred_request_source: Dictionary
var action_id := ""
var caster := ""
var caster_side := ""
var requested_target_side: String
func _init(admitted: DD_Request, target_side: String) -> void:
	request = admitted
	requested_target_side = target_side


func request_fields() -> Dictionary:
	return request.fields().merged({"damage_id": id, "caster": caster, "caster_side": caster_side,
		"requested_target_side": requested_target_side, "request_id": deferred_request_id,
		"request_operation_source": deferred_request_source}, true)
