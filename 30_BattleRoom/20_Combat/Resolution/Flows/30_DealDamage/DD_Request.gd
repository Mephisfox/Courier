class_name DD_Request
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][DamageRequest][Rev: 8] Carry the bound operands of a single hit from any declared effect
## @GenChain: [Effect series or boundary request] -> (capture source, intended recipient, coefficients and provenance) -> [FlowManager_DealDamage]
## @GenUnit: Return: Typed damage inputs and trace fields
## @Invariant: Authority: Bound operands | LegalPath: Deliver once at the owning boundary | Never: Snapshot effective stats before admission

var request_id := ""
var source: String
var requested_target: String
var power_percent: int
var pose_damage: int
var confirms_hit: bool
var skill_id: String
var index: int
var selected_target: String
var operation_source: Dictionary


func _init(source_id: String, target_id: String, attack_percentage: int, energy_amount: int,
		contact: bool = true, skill: String = "", hit_index: int = 0,
		original_target: String = "", origin: Dictionary = {}) -> void:
	source = source_id
	requested_target = target_id
	power_percent = attack_percentage
	pose_damage = energy_amount
	confirms_hit = contact
	skill_id = skill
	index = hit_index
	selected_target = original_target
	operation_source = origin.duplicate(true)


func fields() -> Dictionary:
	var bound := {"source": source, "requested_target": requested_target,
		"power_percent": power_percent, "pose_damage": pose_damage,
		"confirms_hit": confirms_hit, "skill": skill_id, "index": index, "selected_target": selected_target}
	if not request_id.is_empty():
		bound["request_id"] = request_id
		bound["request_operation_source"] = operation_source.duplicate(true)
	return bound


static func for_turn(source_id: String, target_id: String, attack_percentage: int,
		origin: Dictionary = {}) -> DD_Request:
	return DD_Request.new(source_id, target_id, attack_percentage, 0, false,
		"", 0, "", origin)
