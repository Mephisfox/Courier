@tool
class_name OpModifyAttack
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure modify_attack operands
## @GenChain: [Skill or mounted Power] -> (bind modify_attack at its opening) -> [read_attack]
## @GenUnit: Return: Named inputs for modify_attack
## @Invariant: Authority: Static modify_attack parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here

@export_storage var bonus := 0


func _init() -> void:
	super("modify_attack", "read_attack")


func effect_fields(view: InspectorForm, _options: Dictionary) -> void:
	view.field("bonus", TYPE_INT)


func operands() -> Dictionary:
	return {"bonus": bonus}
