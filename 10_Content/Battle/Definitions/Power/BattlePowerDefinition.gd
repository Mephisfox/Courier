@tool
class_name BattlePowerDefinition
extends Resource
## @GenDomain: [10_Content][Combat][Definition][Rev: 8] Describe the mount, lifetime and independent operations of a Power
## @GenChain: [Power resource] -> (mount using lifetime defaults, expose operations at their openings) -> [Resolution]
## @GenUnit: Return: Shared Power definition
## @Invariant: Authority: Static defaults | LegalPath: Resolve through the room catalog | Never: Store a live trigger or formula result here

@export_group("Identity")
@export var id := ""
@export var display_name := ""
## HUD marker and mount caption used by playback.
@export_enum("none", "guard") var presentation := "none"
## Identity labels for type matching. Effects are defined by the operations below.
@export var power_type := PackedStringArray()
@export_group("Lifetime")
@export_enum("unit", "action") var ownership := "unit"
@export_enum("battle", "cycle", "round", "turn_finish", "turn_prepare", "round_prepare") var duration_clock := "battle"
@export var duration := 0
@export_range(1, 1024, 1, "or_greater") var initial_layers := 1
@export_range(1, 1024, 1, "or_greater") var max_layers := 1
@export_group("Reapplication")
@export var per_source := false
@export var stack_layers := false
@export_group("Effects")
@export var operations: Array[BattleOperationSpec] = []:
	set(value):
		operations = value
		if Engine.is_editor_hint():
			for spec in operations:
				if spec != null:
					spec.inspector_owner = "power"
					spec.notify_property_list_changed()
