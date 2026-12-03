class_name FU_Request
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][ActionRequest][Rev: 2] Carry a deferred action selection and its captured operation source
## @GenChain: [RequestAction and current event] -> (freeze selection and origin) -> [Request ready for later action validation]
## @GenUnit: Return: Typed selection and trace fields
## @Invariant: Authority: Original selection and trigger identity | LegalPath: Enqueue through the candidate's pending requests | Never: Authorize or execute the action

var request_id := ""
var actor: String
var skill: String
var selected_target: String
var parent_action_id: String
var operation_source: Dictionary


func _init(actor_id: String, skill_id: String, target_id: String, origin: Dictionary,
		parent_action: String) -> void:
	actor = actor_id
	skill = skill_id
	selected_target = target_id
	parent_action_id = parent_action
	operation_source = origin.duplicate(true)


func fields() -> Dictionary:
	return {"kind": "derived", "request_id": request_id, "actor": actor, "skill": skill,
		"selected_target": selected_target, "parent_action_id": parent_action_id,
		"request_operation_source": operation_source.duplicate(true)}
