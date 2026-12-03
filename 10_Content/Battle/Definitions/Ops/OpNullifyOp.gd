@tool
class_name OpNullifyOp
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure a veto against the selected combat operation
## @GenChain: [Active instance and subject verb] -> (offer at the declared write) -> [Domain verdict]
## @GenUnit: Return: Stable identifier of the operation to veto
## @Invariant: Authority: Authored veto target | LegalPath: Check before the write | Never: Inspect or change a unit here

@export_group("Operation")
@export_enum("change_energy") var target_op := "change_energy"


func _init() -> void:
	super("nullify_op", "energy_write")


func operands() -> Dictionary:
	return {"target_op": target_op}
