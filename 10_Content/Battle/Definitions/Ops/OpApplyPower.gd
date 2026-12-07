@tool
class_name OpApplyPower
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure apply_power operands
## @GenChain: [Skill or mounted Power] -> (bind apply_power at its opening) -> [Effect resolution]
## @GenUnit: Return: Named inputs for apply_power
## @Invariant: Authority: Static apply_power parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here

@export_storage var cast_placement := "after"
@export_storage var power: BattlePowerDefinition


func _init() -> void:
	super("apply_power")


func effect_fields(view: InspectorForm, options: Dictionary) -> void:
	if options.form == "cast":
		view.operand_enum("cast_placement", cast_placement)
	elif cast_placement != "after":
		view.enum_field("cast_placement", PackedStringArray(["after"]), cast_placement)
	view.field("power", TYPE_OBJECT, PROPERTY_HINT_RESOURCE_TYPE, "BattlePowerDefinition")


func linked_resource() -> Resource:
	return power
