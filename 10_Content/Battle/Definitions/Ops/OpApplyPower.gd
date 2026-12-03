@tool
class_name OpApplyPower
extends BattleOperationSpec
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Configure apply_power operands
## @GenChain: [Skill or mounted Power] -> (bind apply_power at its opening) -> [Effect resolution]
## @GenUnit: Return: Named inputs for apply_power
## @Invariant: Authority: Static apply_power parameters | LegalPath: Resolve through the owning battle rule | Never: Write battle state here

@export_group("Operation")
@export_enum("before", "after") var cast_placement := "after"
@export var power: BattlePowerDefinition


func _init() -> void:
	super("apply_power")


func _validate_property(property: Dictionary) -> void:
	super._validate_property(property)
	if property.name == "cast_placement" and (inspector_owner == "power" or timing != "on_cast"):
		property.usage &= ~PROPERTY_USAGE_EDITOR


func linked_resource() -> Resource:
	return power
