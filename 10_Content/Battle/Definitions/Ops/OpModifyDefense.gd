@tool
class_name OpModifyDefense
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure modify_defense operands
## @GenChain: [Skill or mounted Power] -> (bind modify_defense at its opening) -> [read_defense]
## @GenUnit: Return: Named inputs for modify_defense
## @Invariant: Authority: Static modify_defense parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here

@export_storage var bonus := 0


func _init() -> void:
	super("modify_defense", "read_defense")


func effect_fields(view: InspectorForm, _options: Dictionary) -> void:
	view.field("bonus", TYPE_INT)


func operands() -> Dictionary:
	return {"bonus": bonus}
