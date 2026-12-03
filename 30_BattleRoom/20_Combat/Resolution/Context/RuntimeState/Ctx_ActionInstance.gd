class_name Ctx_ActionInstance
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][ActionInstance][Rev: 10] Own one action attempt, its accepted payment, temporary Powers and request source
## @GenChain: [Current Turn and request] -> (retain action identity, counter provenance, temporary Powers and accepted payment) -> [Cast and finish stages]
## @GenUnit: Return: One action instance with stable identity
## @Invariant: Authority: Action identity and action-scoped powers | LegalPath: Attach while this action runs and retire at Finish | Never: Change the phase or install an ActionPower on a unit

const EVENT_FIELDS := ["source", "selected_target", "skill", "action_kind", "action_id", "turn_id",
	"parent_action_id", "request_operation_source"]

var id: String
var turn_id: String
var actor: String
var skill: String
var selected_target: String
var kind: String
var parent_action_id: String
var counter_source: Dictionary
var request_id: String
var request_operation_source: Dictionary
var valid_fields: bool
var payment: Dictionary = {}
var powers: Dictionary = {}
var claimed_operations: Dictionary = {}
var adopted_operations: Dictionary = {}


func _init(action_id: String, current_turn_id: String, request: Dictionary) -> void:
	id = action_id
	turn_id = current_turn_id
	valid_fields = request.get("actor") is String and request.get("skill") is String \
		and request.get("selected_target") is String and request.get("kind") is String
	if valid_fields:
		actor = request["actor"]
		skill = request["skill"]
		selected_target = request["selected_target"]
		kind = request["kind"]
	parent_action_id = str(request.get("parent_action_id", ""))
	counter_source = request.get("counter_source", {})
	request_id = str(request.get("request_id", ""))
	request_operation_source = request.get("request_operation_source", {}).duplicate(true)


func event_fields() -> Dictionary:
	return {
		"source": actor, "selected_target": selected_target, "skill": skill, "action_kind": kind,
		"action_id": id, "turn_id": turn_id, "parent_action_id": parent_action_id,
		"request_operation_source": request_operation_source.duplicate(true),
	}
