class_name Validate_Operation
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Validation][Rev: 4] Admit operations through their real cast, response or formula opening
## @GenChain: [Resource and owning definition] -> (check authoring choices, operands and settlement order) -> [Diagnostic]
## @GenUnit: Return: First invalid selector, operand, placement or unresolved combination
## @Invariant: Authority: Static configuration checks | LegalPath: Use the same binding as settlement | Never: Maintain a separate vocabulary or grant a missing point

static func error(spec: BattleOperationSpec, power: BattlePowerDefinition = null) -> String:
	if spec == null:
		return "空 Op 配置"
	var owner := "skill" if power == null else "power"
	var choices := Ctx_OpOpenings.form(spec.op, spec.timing, owner, power)
	if choices.is_empty():
		return "%s 的 timing = %s 未开放给 %s，可选 %s" % [owner, spec.timing, spec.op,
				", ".join(Ctx_OpOpenings.timings(spec.op, owner, power))]
	var field_error := Ctx_OpOpenings.field_error(spec, choices)
	if field_error.is_empty():
		field_error = operand_error(spec, choices)
	return "" if field_error.is_empty() else "%s：%s" % [spec.timing, field_error]


static func operand_error(spec: BattleOperationSpec, choices: Dictionary) -> String:
	for field: String in choices.operand_ranges:
		var bounds: Array = choices.operand_ranges[field]
		var value: int = spec.get(field)
		if value < bounds[0]:
			return "%s = %d，最小为 %d" % [field, value, bounds[0]]
		if bounds.size() == 2 and value > bounds[1]:
			return "%s = %d，最大为 %d" % [field, value, bounds[1]]
	for field: String in choices.operand_choices:
		var available: Array = choices.operand_choices[field]
		if spec.get(field) not in available:
			return "%s = %s，可选 %s" % [field, spec.get(field), ", ".join(available)]
	var implementation: Script = choices.implementation
	if implementation.has_method("operand_error"):
		return implementation.operand_error(spec)
	return ""


static func order_error(specs: Array[BattleOperationSpec], cast: bool) -> String:
	var at_point := {}
	for index in specs.size():
		var spec := specs[index]
		var point := Flow_CastOpenings.point_for(spec) if cast else spec.timing
		var prior_indices: Array = at_point.get(point, [])
		for prior_index: int in prior_indices:
			var earlier := specs[prior_index]
			if _exclusive(earlier, spec):
				continue
			var reason := _unresolved(earlier, spec)
			if not reason.is_empty():
				return "%s 条目 %d (%s) 与 %d (%s) %s" % [point, prior_index + 1, earlier.op, index + 1, spec.op, reason]
		prior_indices.append(index)
		at_point[point] = prior_indices
	return ""


static func _unresolved(first: BattleOperationSpec, second: BattleOperationSpec) -> String:
	var formula: Dictionary = Ctx_OpOpenings.FORMULAS.get(second.timing, {})
	if not formula.is_empty():
		if formula.combine == "share":
			return "同一实例的两份提议缺少采纳和耗层裁决"
		if formula.combine == "damage_factor":
			return Hook_DamageTaken.order_error(first, second)
		return ""
	if first.describe() == second.describe():
		return ""
	return "精力收支缺少结算顺序裁决" if first is OpChangeEnergy and second is OpChangeEnergy else "缺少结算顺序裁决"


## Check only a concrete holder's equipped Powers. Dynamic co-installations are checked
## again by the receiving domain on the available contributions of the actual hit.
static func starting_powers_error(catalog: BattleCatalog, unit: BattleUnitDefinition) -> String:
	var mounted: Array[Dictionary] = []
	for power_id: String in unit.starting_powers:
		var power := catalog.power(power_id)
		for slot in power.operations.size():
			var modifier := power.operations[slot]
			if modifier.timing != Hook_DamageTaken.MITIGATION.event:
				continue
			for prior in mounted:
				var previous: BattleOperationSpec = prior.spec
				if _exclusive(previous, modifier):
					continue
				var conflict := Hook_DamageTaken.order_error(previous, modifier)
				if not conflict.is_empty():
					return "%s 已装配的 %s[%d] / %s[%d]：%s" % [unit.id, prior.power, prior.slot + 1, power_id, slot + 1, conflict]
			mounted.append({"power": power_id, "slot": slot, "spec": modifier})
	return ""


static func _exclusive(a: BattleOperationSpec, b: BattleOperationSpec) -> bool:
	var comparisons := {"lt": 1, "eq": 2, "gt": 4, "lte": 3, "gte": 6, "ne": 5}
	for left: Dictionary in a.conditions:
		for right: Dictionary in b.conditions:
			if left.left != right.left or not str(left.left).begins_with("event."):
				continue
			if _field_reference(left.right) or _field_reference(right.right):
				continue
			if left.right != right.right:
				if left.compare == "eq" and right.compare == "eq":
					return true
			elif (int(comparisons[left.compare]) & int(comparisons[right.compare])) == 0:
				return true
	return false


static func _field_reference(value: Variant) -> bool:
	return value is String and (value.begins_with("event.") or value.begins_with("power.") or value.begins_with("battle."))
