@tool
class_name OpChangeEnergy
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure change_energy operands
## @GenChain: [Skill or mounted Power] -> (bind change_energy at its opening) -> [Effect resolution]
## @GenUnit: Return: Named inputs for change_energy
## @Invariant: Authority: Static change_energy parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here

@export_group("Operation")
@export var amount := 0
@export_enum("fixed", "event.actual_damage", "event.actual_pose_damage", "event.actual_energy", "event.actual_healing") var amount_from := "fixed"


func _init() -> void:
	super("change_energy")


func operands() -> Dictionary:
	if amount_from == "fixed":
		return {"amount": amount}
	return {"amount": amount_from}
