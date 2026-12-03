@tool
class_name OpChangeCharge
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure change_charge operands
## @GenChain: [Skill or mounted Power] -> (bind change_charge at its opening) -> [Effect resolution]
## @GenUnit: Return: Named inputs for change_charge
## @Invariant: Authority: Static change_charge parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here

@export_group("Operation")
@export var amount := 0


func _init() -> void:
	super("change_charge")


func operands() -> Dictionary:
	return {"amount": amount}
