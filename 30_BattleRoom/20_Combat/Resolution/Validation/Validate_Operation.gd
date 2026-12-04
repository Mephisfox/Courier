class_name Validate_Operation
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Validation][Rev: 3] Admit operations through their real cast, response or formula opening
## @GenChain: [Resource, owning declaration and available operands] -> (check attachment and order) -> [Diagnostic]
## @GenUnit: Return: First invalid selector, operand, placement or unresolved combination
## @Invariant: Authority: Static configuration checks | LegalPath: Use the same binding as settlement | Never: Maintain a separate vocabulary or grant a missing point

const IDENTITIES := ["none", "cycle", "round", "turn", "action", "damage"]


static func error(spec: BattleOperationSpec, power: BattlePowerDefinition = null) -> String:
	if spec == null:
		return "空 Op 配置"
	var binding := Ctx_OpOpenings.binding(spec.timing, spec.op)
	if binding.is_empty():
		return "时点 %s 没有接入动词 %s" % [spec.timing, spec.op]
	if spec.target not in Ctx_OpOpenings.targets(spec.timing):
		return "时点 %s 没有目标 %s" % [spec.timing, spec.target]
	if spec.spend_when not in binding.spending:
		return "%s 的 spend_when 不能为 %s，可选 %s" % [spec.timing, spec.spend_when, ", ".join(binding.spending)]
	if power == null:
		if spec.timing != "on_cast" or spec.scope != "field" or not spec.conditions.is_empty() or spec.once_per != "none" or spec.spend_layers != 0:
			return "Skill 的施放配置或触发耗用无效"
		return _effect_error(spec, binding.implementation, [])
	if spec.timing == "on_cast":
		return "Power 需要一个实际开放的条件或公式时点"
	if spec.spend_layers < 0 or (spec.spend_when == "none") != (spec.spend_layers == 0) or spec.spend_layers > power.max_layers:
		return "耗层无效"
	var formula: Dictionary = Ctx_OpOpenings.FORMULAS.get(spec.timing, {})
	if not formula.is_empty():
		return _formula_error(spec, binding.implementation, power, formula)
	var point := Ctx_FactContractIndex.get_contract(spec.timing)
	if spec.scope not in Ctx_FactContractIndex.scopes(point):
		return "时点 %s 没有开放范围 %s" % [spec.timing, spec.scope]
	if spec.scope == "source" and "source" not in point.fields or spec.scope == "target" and str(point.target_field).is_empty():
		return "时点没有所选的来源或目标"
	if spec.once_per not in IDENTITIES or spec.once_per != "none" and not Ctx_FactContractIndex.provides_identity(point, spec.once_per):
		return "时点缺少限次身份 %s" % spec.once_per
	if spec.scope == "expired_instance" and power.duration_clock == "battle":
		return "响应期限或耗层无效"
	var linked := spec.linked_resource() as BattlePowerDefinition
	if linked != null and linked.ownership == "action" and not Ctx_FactContractIndex.provides_identity(point, "action"):
		return "挂载 Action Power 缺少行动上下文"
	return _effect_error(spec, binding.implementation, point.fields)


static func _effect_error(spec: BattleOperationSpec, implementation: Script, fields: Array) -> String:
	if not _conditions_valid(spec, fields):
		return "条件引用了该时点不提供的字段"
	if spec.segments < 1 or spec.distribution not in BattleOperationSpec.Distribution.values() or spec.bounce_count < 0:
		return "段数或分发规则无效"
	if (spec.distribution == BattleOperationSpec.Distribution.BOUNCE) != (spec.bounce_count > 0):
		return "弹射次数无效"
	if implementation.DISTRIBUTION == "group" and (spec.segments != 1 or spec.distribution not in [BattleOperationSpec.Distribution.NONE, BattleOperationSpec.Distribution.GROUP]):
		return "该 Op 只接受单段单体或群体"
	if implementation.DISTRIBUTION == "single" and (spec.segments != 1 or spec.distribution != BattleOperationSpec.Distribution.NONE):
		return "该 Op 只接受单段单体"
	return "" if implementation.valid(spec, func(value): return Ctx_ConditionEvaluator.value_is_valid(value, fields)) else "动词参数无效"


static func _formula_error(spec: BattleOperationSpec, implementation: Script, power: BattlePowerDefinition, point: Dictionary) -> String:
	if spec.scope != "field" or spec.once_per != "none" or spec.segments != 1 or spec.distribution != BattleOperationSpec.Distribution.NONE or spec.bounce_count != 0:
		return "公式范围、限次或分发无效"
	if power.ownership == "action" and (spec.spend_layers > 0 or point.combine == "share"):
		return "公式耗用或归属无效"
	if not _conditions_valid(spec, point.get("fields", [])):
		return "公式条件引用了该读点不提供的字段"
	return "" if implementation.valid(spec, Callable()) else "贡献或提议参数无效"


static func _conditions_valid(spec: BattleOperationSpec, fields: Array) -> bool:
	for condition: Dictionary in spec.conditions:
		if condition.get("compare") not in Ctx_ConditionEvaluator.COMPARISONS:
			return false
		if not Ctx_ConditionEvaluator.value_is_valid(condition.get("left"), fields) or not Ctx_ConditionEvaluator.value_is_valid(condition.get("right"), fields):
			return false
	return true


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
