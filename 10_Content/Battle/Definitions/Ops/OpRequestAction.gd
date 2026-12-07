@tool
class_name OpRequestAction
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure request_action operands
## @GenChain: [Skill or mounted Power] -> (bind request_action at its opening) -> [Effect resolution]
## @GenUnit: Return: Named inputs for request_action
## @Invariant: Authority: Static request_action parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here

@export_storage var skill: BattleSkill


func _init() -> void:
	super("request_action")


func effect_fields(view: InspectorForm, _options: Dictionary) -> void:
	view.field("skill", TYPE_OBJECT, PROPERTY_HINT_RESOURCE_TYPE, "BattleSkill")


func linked_resource() -> Resource:
	return skill
