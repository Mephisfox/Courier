@tool
class_name OpModifyDamageTaken
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure modify_damage_taken operands
## @GenChain: [Skill or mounted Power] -> (bind modify_damage_taken at its opening) -> [damage_mitigation]
## @GenUnit: Return: Named inputs for modify_damage_taken
## @Invariant: Authority: Static modify_damage_taken parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here

@export_storage var percent := 100
## Explicitly select the receiving multiplier bucket when combining reductions.
## Existing resources which omit this field retain their unclassified legacy placement.
@export_storage var factor_group := "legacy_unspecified"


func _init() -> void:
	super("modify_damage_taken", "damage_mitigation")


func effect_fields(view: InspectorForm, _options: Dictionary) -> void:
	view.operand_number("percent")
	view.operand_enum("factor_group", factor_group)


func operands() -> Dictionary:
	return {"percent": percent, "factor_group": factor_group}
