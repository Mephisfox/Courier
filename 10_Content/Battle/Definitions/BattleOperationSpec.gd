@tool
class_name BattleOperationSpec
extends Resource
## @GenDomain: [10_Content][Combat][Definition][Rev: 4] Describe one independently triggered operation shared by Skill and Power
## @GenChain: [Owner and concrete verb] -> (bind the declared opening, target and typed operands) -> [One effect or formula contribution]
## @GenUnit: Return: Static operands for the consuming battle rule
## @Invariant: Authority: Authored inputs | LegalPath: Interpret at the declared opening | Never: Store execution order or live trigger state here

enum Distribution { NONE, SPLASH, GROUP, BOUNCE }

@export_group("Trigger")
@export var timing := "on_cast":
	set(value):
		timing = value
		notify_property_list_changed()
@export_enum("field", "field_and_reserve", "target", "source", "expired_instance") var scope := "field"
@export var conditions: Array[Dictionary] = []
@export_group("Target")
@export var target := ""
@export_group("Limit and cost")
@export_enum("none", "cycle", "round", "turn", "action", "damage") var once_per := "none"
@export var spend_when := "none"
@export_range(0, 1024, 1, "or_greater") var spend_layers := 0
@export_group("Visits")
@export_range(1, 1024, 1, "or_greater") var segments := 1
@export var distribution := Distribution.NONE
@export_range(0, 1024, 1, "or_greater") var bounce_count := 0

var op: String
var inspector_owner := ""


func _validate_property(property: Dictionary) -> void:
	if property.name == "timing":
		var choices := Ctx_OpOpenings.timings(op, inspector_owner)
		property.hint = PROPERTY_HINT_ENUM
		property.hint_string = ",".join(choices)
		if choices.size() == 1 and timing == choices[0]:
			property.usage |= PROPERTY_USAGE_READ_ONLY
	if inspector_owner == "skill" and property.name in ["scope", "conditions", "once_per", "spend_when", "spend_layers"]:
		property.usage &= ~PROPERTY_USAGE_EDITOR
	if property.name == "target":
		property.hint = PROPERTY_HINT_ENUM
		property.hint_string = ",".join(Ctx_OpOpenings.targets(timing))
	if property.name == "spend_when":
		var choices := PackedStringArray(Ctx_OpOpenings.binding(timing, op).get("spending", []))
		property.hint = PROPERTY_HINT_ENUM
		property.hint_string = ",".join(choices)
		if choices.size() == 1 and spend_when == choices[0]:
			property.usage |= PROPERTY_USAGE_READ_ONLY


func _init(verb := "", opening := "", receiver := "power.holder") -> void:
	op = verb
	if not opening.is_empty():
		timing = opening
		target = receiver


func operands() -> Dictionary:
	return {}


func linked_resource() -> Resource:
	return null


func describe() -> Dictionary:
	var linked := linked_resource()
	return {"op": op, "timing": timing, "scope": scope, "target": target, "conditions": conditions.duplicate(true),
		"once_per": once_per, "spend_when": spend_when, "spend_layers": spend_layers, "segments": segments,
		"distribution": Distribution.find_key(distribution), "bounce_count": bounce_count,
		"arguments": operands(), "reference": "" if linked == null else linked.get("id")}
