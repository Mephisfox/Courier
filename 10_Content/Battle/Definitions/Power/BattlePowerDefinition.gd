@tool
class_name BattlePowerDefinition
extends Resource
## @GenDomain: [10_Content][Combat][Definition][Rev: 10] Expose Power mount, lifetime, reapplication and operation settings
## @GenChain: [Inspector selection or saved resource] -> (store mount location, clock, layer rules and independent operations) -> [Catalog and resolution]
## @GenUnit: Return: Shared Power definition
## @Invariant: Authority: Static defaults | LegalPath: Resolve through the room catalog | Never: Store a live trigger or formula result here

const MOUNT_LOCATIONS := ["unit", "action"]
const DURATION_CLOCKS := ["none", "cycle", "round_finish", "round_prepare", "turn_finish", "turn_prepare"]

@export_storage var mount_location := "unit":
	set(value):
		mount_location = value
		_refresh_op_forms()
@export_storage var duration_clock := "none":
	set(value):
		match value:
			"battle": duration_clock = "none"
			"round": duration_clock = "round_finish"
			_: duration_clock = value
		_refresh_op_forms()
@export_storage var duration := 0
var _bound_ops: Array[BattleOperationSpec] = []

@export_storage var operations: Array[BattleOperationSpec] = []:
	set(value):
		operations = value
		if Engine.is_editor_hint() or not _bound_ops.is_empty():
			_bound_ops = BattleOperationSpec.bind_list(self, _bound_ops, value)


@export_group("Identity")
@export var id := ""
@export_group("Presentation")
@export var display_name := ""
## HUD marker and mount caption used by playback.
@export_enum("none", "guard") var presentation := "none"
@export_group("Category")
## Identity labels for type matching. Effects are defined by the operations below.
@export var power_type := PackedStringArray()

@export_group("Mount and Duration", "inspector_")
@export_enum("Unit", "Current Action") var inspector_mount_location: int:
	get:
		return MOUNT_LOCATIONS.find(mount_location)
	set(value):
		mount_location = MOUNT_LOCATIONS[value]
		if mount_location == "action":
			duration_clock = "none"
			duration = 0
		notify_property_list_changed()
@export var inspector_expiry := "Removed at the end of the current Action."
@export_enum("None", "Cycle Finish", "Round Finish", "Round Prepare", "Turn Finish", "Turn Prepare") var inspector_duration_clock: int:
	get:
		return DURATION_CLOCKS.find(duration_clock)
	set(value):
		duration_clock = DURATION_CLOCKS[value]
		duration = maxi(1, duration) if has_duration_clock() else 0
		notify_property_list_changed()
@export_range(1, 1024, 1, "or_greater") var inspector_duration: int:
	get:
		return duration
	set(value):
		duration = value

@export_group("Layers")
@export_range(1, 1024, 1, "or_greater") var initial_layers := 1
@export_range(1, 1024, 1, "or_greater") var max_layers := 1:
	set(value):
		max_layers = value
		_refresh_op_forms()
## Track a separate instance for each applier on the same target.
@export var per_source := false
@export var stack_layers := false:
	set(value):
		stack_layers = value
		notify_property_list_changed()
## Layers added to an existing stack on each reapplication, up to Max Layers.
@export_range(1, 1024, 1, "or_greater") var layers_per_reapply := 1
@export_group("Abilities")
@export var op_list: Array[BattleOperationSpec]:
	get:
		_bound_ops = BattleOperationSpec.bind_list(self, _bound_ops, operations)
		return operations
	set(value):
		_bound_ops = BattleOperationSpec.bind_list(self, _bound_ops, value, true)
		operations = value


func _refresh_op_forms() -> void:
	for spec in _bound_ops:
		if spec != null:
			spec.refresh_inspector()


func _set(property: StringName, value: Variant) -> bool:
	if property != &"ownership":
		return false
	mount_location = value
	return true


func has_duration_clock() -> bool:
	return duration_clock != "none"


func _validate_property(property: Dictionary) -> void:
	match property.name:
		"op_list", "inspector_mount_location", "inspector_expiry", "inspector_duration_clock", "inspector_duration":
			property.usage &= ~PROPERTY_USAGE_STORAGE
	match property.name:
		"layers_per_reapply":
			if not stack_layers:
				property.usage &= ~PROPERTY_USAGE_EDITOR
		"inspector_expiry":
			property.usage |= PROPERTY_USAGE_READ_ONLY
			if mount_location != "action":
				property.usage &= ~PROPERTY_USAGE_EDITOR
		"inspector_duration_clock":
			if mount_location == "action":
				property.usage &= ~PROPERTY_USAGE_EDITOR
		"inspector_duration":
			if mount_location == "action" or not has_duration_clock():
				property.usage &= ~PROPERTY_USAGE_EDITOR
