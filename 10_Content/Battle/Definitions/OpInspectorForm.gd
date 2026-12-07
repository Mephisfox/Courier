@tool
extends RefCounted
## @GenDomain: [10_Content][Combat][View][Rev: 1] Build native Inspector properties for one operation
## @GenChain: [Verb, hosts and selected opening] -> (intersect choices and display relevant operands) -> [Editable form]
## @GenUnit: Return: Editor-only properties and their relation to stored values
## @Invariant: Authority: Native field projection | LegalPath: Query the shared contract | Never: Admit an operation at runtime

const Conditions = preload("res://10_Content/Battle/Definitions/OpConditions.gd")
const NONE := "None"
const REMOVE := "Remove condition"
const KEEP := "Keep stored condition"

var properties: Array[Dictionary] = []
var _choices := {}
var _fields := {}
var _timings := PackedStringArray()


func build(spec: Resource, hosts: Dictionary) -> void:
	var host_list: Array = []
	for host_id in hosts.keys():
		var host: Resource = hosts[host_id].get_ref()
		if host == null:
			hosts.erase(host_id)
		else:
			host_list.append(host)
	if host_list.is_empty():
		host_list.append(null)
	for index in host_list.size():
		var host: Resource = host_list[index]
		var power := host as BattlePowerDefinition
		var owner := "" if host == null else ("skill" if power == null else "power")
		var timings := Ctx_OpOpenings.compatible_timings(spec, owner, power)
		var form := Ctx_OpOpenings.form(spec.op, spec.timing, owner, power)
		if index == 0:
			_timings = timings
			_choices = form
		else:
			_timings = _intersection(_timings, timings)
			if form.is_empty():
				_choices = {}
			elif not _choices.is_empty() and form.spend_max >= 0:
				_choices.spend_max = mini(_choices.spend_max, form.spend_max)

	group("Response")
	enum_field("timing", _timings, spec.timing)
	if _choices.is_empty():
		message("opening_error", "No available binding at this Timing for these hosts.")
		return
	if _choices.form == "response":
		enum_field("scope", _choices.scope, spec.scope)
		if _choices.once_per.size() > 1 or spec.once_per != "none":
			enum_field("once_per", _choices.once_per, spec.once_per)
	_condition_fields(spec)
	group("Target")
	enum_field("target", _choices.target, spec.target)
	var before := properties.size()
	group("Effect")
	spec.effect_fields(self, _choices)
	if properties.size() == before + 1:
		properties.pop_back()
	_cost_fields(spec)
	_delivery_fields(spec)
	var problem := Ctx_OpOpenings.field_error(spec, _choices)
	if problem.is_empty():
		problem = Validate_Operation.operand_error(spec, _choices)
	if not problem.is_empty():
		group("Configuration")
		message("configuration_error", problem)


func _intersection(first: PackedStringArray, second: PackedStringArray) -> PackedStringArray:
	var result := PackedStringArray()
	for entry in first:
		if entry in second:
			result.append(entry)
	return result


func _condition_fields(spec: Resource) -> void:
	var offered: PackedStringArray = _choices.get("condition_ids", PackedStringArray())
	var displayed_indices := []
	for slot in offered.size():
		var id := offered[slot]
		var index := _find_condition(spec.conditions, id)
		var value := NONE if index < 0 else Conditions.label(id)
		var key := "condition_%d" % slot
		enum_field(key, PackedStringArray([NONE, Conditions.label(id)]), value)
		_fields[key].value = value
		_fields[key].predicate = id
		if index < 0:
			continue
		displayed_indices.append(index)
		for param in Conditions.parameters(id):
			var param_key := key + "_" + str(param.label).to_snake_case().replace(" ", "_")
			field(param_key, param.type, param.hint, param.hint_string)
			_fields[param_key].row_key = param.name
			_fields[param_key].row_index = index

	for index in spec.conditions.size():
		if index in displayed_indices:
			continue
		var key := "stored_condition_%d" % index
		message(key + "_operands", str(spec.conditions[index]))
		enum_field(key, PackedStringArray([KEEP, REMOVE]), KEEP)
		_fields[key].value = KEEP
		_fields[key].stored_index = index


func _find_condition(rows: Array, id: String) -> int:
	for index in rows.size():
		if Conditions.identify(rows[index]) == id:
			return index
	return -1


func _cost_fields(spec: Resource) -> void:
	var modes: PackedStringArray = _choices.spend_when
	if modes.size() <= 1 and spec.spend_layers == 0 and spec.spend_when == "none":
		return
	group("Cost")
	var maximum: int = _choices.spend_max if modes.size() > 1 else 0
	var range_hint := "0,%d,1" % maximum if maximum >= 0 else "0,1024,1,or_greater"
	field("layer_cost", TYPE_INT, PROPERTY_HINT_RANGE, range_hint)
	_fields.layer_cost.stored = "spend_layers"
	if spec.spend_layers == 0 and spec.spend_when == "none":
		return
	var spend_rule := modes[1] if modes.size() > 1 else "none"
	field("spend_when", TYPE_STRING, PROPERTY_HINT_NONE, "", true)
	_fields.spend_when.value = spend_rule


func _delivery_fields(spec: Resource) -> void:
	var modes: Array = _choices.distribution
	if not _choices.segments and modes.size() == 1 and spec.segments == 1 and spec.distribution in modes and spec.bounce_count == 0:
		return
	group("Delivery")
	if _choices.segments:
		field("segments", TYPE_INT, PROPERTY_HINT_RANGE, "1,1024,1,or_greater")
	elif spec.segments != 1:
		correct_number("segments", 1, spec.segments)
	if modes.size() > 1 or spec.distribution not in modes:
		var labels := PackedStringArray()
		for mode in modes:
			var label: String = "Single" if mode == spec.Distribution.NONE else spec.Distribution.find_key(mode).capitalize()
			labels.append("%s:%d" % [label, mode])
		field("distribution", TYPE_INT, PROPERTY_HINT_ENUM, ",".join(labels))
		_fields.distribution.allowed = modes
	if spec.distribution == spec.Distribution.BOUNCE and spec.Distribution.BOUNCE in modes:
		field("bounce_count", TYPE_INT, PROPERTY_HINT_RANGE, "1,1024,1,or_greater")
	elif spec.bounce_count != 0:
		correct_number("bounce_count", 0, spec.bounce_count)


func group(title: String) -> void:
	properties.append({"name": title, "type": TYPE_NIL, "hint_string": "form_", "usage": PROPERTY_USAGE_GROUP})


func enum_field(key: String, options: PackedStringArray, current: String) -> void:
	if options.is_empty():
		message(key, current)
		return
	if current not in options:
		message(key + "_stored", current)
	field(key, TYPE_STRING, PROPERTY_HINT_ENUM, ",".join(options), options.size() == 1 and current in options)
	_fields[key].allowed = options


func operand_number(key: String) -> void:
	var limits: Array = _choices.operand_ranges.get(key, [])
	if limits.is_empty():
		field(key, TYPE_INT)
		return
	var range_hint := "%d,%d,1" % [limits[0], limits[1]] if limits.size() == 2 else "%d,1024,1,or_greater" % limits[0]
	field(key, TYPE_INT, PROPERTY_HINT_RANGE, range_hint)


func correct_number(key: String, required: int, stored: int) -> void:
	message(key + "_stored", str(stored))
	field(key, TYPE_INT, PROPERTY_HINT_ENUM, "%d:%d" % [required, required])
	_fields[key].allowed = [required]


func operand_enum(key: String, current: String) -> void:
	enum_field(key, PackedStringArray(_choices.operand_choices[key]), current)


func field(key: String, type: int, hint := PROPERTY_HINT_NONE, hint_string := "", read_only := false) -> void:
	var usage := PROPERTY_USAGE_EDITOR | (PROPERTY_USAGE_READ_ONLY if read_only else 0)
	properties.append({"name": "form_" + key, "type": type, "hint": hint, "hint_string": hint_string, "usage": usage})
	_fields[key] = {"read_only": read_only}


func message(key: String, value: String) -> void:
	field(key, TYPE_STRING, PROPERTY_HINT_NONE, "", true)
	_fields[key].value = value


func read_field(spec: Resource, property: StringName) -> Variant:
	var key := property.trim_prefix("form_")
	var info: Dictionary = _fields.get(key, {})
	if info.has("value"):
		return info.value
	if info.has("row_key"):
		return spec.conditions[info.row_index].get(info.row_key)
	return spec.get(info.get("stored", key)) if not info.is_empty() else null


func write_field(spec: Resource, property: StringName, value: Variant) -> bool:
	var key := property.trim_prefix("form_")
	var info: Dictionary = _fields.get(key, {})
	# Native Inspector undo can target a removed repair row after that row left the form.
	if key.begins_with("stored_condition_") and value == KEEP and spec.restore_condition(key):
		return true
	if info.is_empty() or info.read_only or (info.has("allowed") and value not in info.allowed):
		return false
	if info.has("row_key"):
		spec.conditions[info.row_index][info.row_key] = value
	elif info.has("predicate"):
		var id: String = info.predicate
		var index := _find_condition(spec.conditions, id)
		if value == NONE and index >= 0:
			spec.remove_condition(id, index)
		elif value != NONE and index < 0 and not spec.restore_condition(id):
			spec.conditions.append(Conditions.make(id))
	elif info.has("stored_index"):
		if value != REMOVE:
			return false
		spec.remove_condition(key, info.stored_index)
	elif key == "layer_cost":
		if value < 0 or (_choices.spend_max >= 0 and value > _choices.spend_max):
			return false
		if value > 0 and _choices.spend_when.size() <= 1:
			return false
		spec.spend_layers = value
		spec.spend_when = "none" if value == 0 else _choices.spend_when[1]
	elif key == "timing":
		spec.timing = value
		var new_options := Ctx_OpOpenings.form(spec.op, value, "")
		if spec.scope not in new_options.scope:
			spec.scope = "field" if "field" in new_options.scope else new_options.scope[0]
	elif key == "distribution":
		spec.edit_distribution(value)
	else:
		spec.edit_operand(key, value)
	return true
