@tool
class_name OpChangeCharge
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure change_charge operands
## @GenChain: [Skill or mounted Power] -> (bind change_charge at its opening) -> [Effect resolution]
## @GenUnit: Return: Named inputs for change_charge
## @Invariant: Authority: Static change_charge parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here

@export_storage var amount := 0


func _init() -> void:
	super("change_charge")


func effect_fields(view: InspectorForm, _options: Dictionary) -> void:
	view.field("amount", TYPE_INT)


func operands() -> Dictionary:
	return {"amount": amount}
