@tool
class_name OpModifyHealingReceived
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure modify_healing_received operands
## @GenChain: [Skill or mounted Power] -> (bind modify_healing_received at its opening) -> [healing_received]
## @GenUnit: Return: Named inputs for modify_healing_received
## @Invariant: Authority: Static modify_healing_received parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here

@export_storage var percent := 100


func _init() -> void:
	super("modify_healing_received", "healing_received")


func effect_fields(view: InspectorForm, _options: Dictionary) -> void:
	view.operand_number("percent")


func operands() -> Dictionary:
	return {"percent": percent}
