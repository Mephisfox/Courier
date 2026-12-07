@tool
class_name OpShareDamage
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure share_damage operands
## @GenChain: [Skill or mounted Power] -> (bind share_damage at its opening) -> [damage_allocation]
## @GenUnit: Return: Named inputs for share_damage
## @Invariant: Authority: Static share_damage parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here

@export_storage var percent := 50


func _init() -> void:
	super("share_damage", "damage_allocation", "power.source")


func effect_fields(view: InspectorForm, _options: Dictionary) -> void:
	view.operand_number("percent")


func operands() -> Dictionary:
	return {"percent": percent}
