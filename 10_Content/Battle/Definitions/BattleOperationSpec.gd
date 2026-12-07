@tool
class_name BattleOperationSpec
extends Resource
## @GenDomain: [10_Content][Combat][Definition][Rev: 5] Store one verb and expose the authoring form for its opening
## @GenChain: [Concrete verb and owning Skill or Power] -> (project the shared opening contract) -> [Inspector fields and stored inputs]
## @GenUnit: Return: Static operands for the consuming battle rule
## @Invariant: Authority: Authored values | LegalPath: Validate stored inputs at their declared opening | Never: Rewrite a loaded resource to make it legal

const InspectorForm = preload("res://10_Content/Battle/Definitions/OpInspectorForm.gd")

enum Distribution { NONE, SPLASH, GROUP, BOUNCE }

@export_storage var timing := "on_cast"
@export_storage var scope := "field"
@export_storage var conditions: Array[Dictionary] = []
@export_storage var target := ""
@export_storage var once_per := "none"
@export_storage var spend_when := "none"
@export_storage var spend_layers := 0
@export_storage var segments := 1
@export_storage var distribution := Distribution.NONE
@export_storage var bounce_count := 0

var op: String
var _hosts := {}
var _form: InspectorForm
# Native property undo restores the whole removed predicate, including its parameter and position.
var _removed_conditions := {}
var _previous_bounce_count := 1


func _init(verb := "", opening := "", receiver := "power.holder") -> void:
	op = verb
	if not opening.is_empty():
		timing = opening
		target = receiver


## Called by the two authoring lists. Keep a snapshot because the native Array editor can edit in place.
static func bind_list(host: Resource, previous: Array[BattleOperationSpec], current: Array[BattleOperationSpec], new_entries := false) -> Array[BattleOperationSpec]:
	if current == previous:
		return previous
	var host_id := host.get_instance_id()
	for spec in previous:
		if spec != null and spec not in current:
			spec._hosts.erase(host_id)
			spec.refresh_inspector()
	for spec in current:
		if spec == null or spec._hosts.has(host_id):
			continue
		if new_entries and spec._hosts.is_empty() and spec.resource_path.is_empty() and spec.target.is_empty():
			spec._initialize_for_host(host)
		spec._hosts[host_id] = weakref(host)
		spec.refresh_inspector()
	return current.duplicate()


func _initialize_for_host(host: Resource) -> void:
	# This runs only when inserting a new, unbound resource through the editor's Op List.
	var power := host as BattlePowerDefinition
	var owner := "skill" if power == null else "power"
	var openings := Ctx_OpOpenings.timings(op, owner, power)
	if openings.is_empty():
		return
	if timing not in openings:
		timing = openings[0]
	var options := Ctx_OpOpenings.form(op, timing, owner, power)
	if not options.is_empty():
		target = options.target[0]
		if not options.scope.is_empty() and scope not in options.scope:
			scope = options.scope[0]


func refresh_inspector() -> void:
	_form = null
	notify_property_list_changed()


func _get_property_list() -> Array[Dictionary]:
	_form = InspectorForm.new()
	if op.is_empty():
		_form.group("Configuration")
		_form.message("configuration_error", "Choose a concrete Op in the owning Op List.")
	else:
		_form.build(self, _hosts)
	return _form.properties


func _get(property: StringName) -> Variant:
	if not property.begins_with("form_"):
		return null
	if _form == null:
		_get_property_list()
	return _form.read_field(self, property) if _form != null else null


func _set(property: StringName, value: Variant) -> bool:
	if not property.begins_with("form_"):
		return false
	if _form == null:
		_get_property_list()
	if _form == null or not _form.write_field(self, property, value):
		return false
	emit_changed()
	refresh_inspector()
	return true


func _validate_property(property: Dictionary) -> void:
	# The concrete script class names each Op in the native resource picker.
	if property.name == "resource_name":
		property.usage &= ~PROPERTY_USAGE_EDITOR


func remove_condition(key: String, index: int) -> void:
	_removed_conditions[key] = {"index": index, "row": conditions[index].duplicate(true)}
	conditions.remove_at(index)


func restore_condition(key: String) -> bool:
	if not _removed_conditions.has(key):
		return false
	var removed: Dictionary = _removed_conditions[key]
	_removed_conditions.erase(key)
	conditions.insert(mini(removed.index, conditions.size()), removed.row)
	return true


func effect_fields(_view: InspectorForm, _options: Dictionary) -> void:
	pass


func edit_operand(field: String, value: Variant) -> void:
	set(field, value)


func edit_distribution(next: int) -> void:
	if distribution == next:
		return
	if distribution == Distribution.BOUNCE:
		_previous_bounce_count = bounce_count
	bounce_count = maxi(1, _previous_bounce_count) if next == Distribution.BOUNCE else 0
	distribution = next as Distribution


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
