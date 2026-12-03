class_name Validate_PowerResponse
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Schema][Rev: 12] Validate a Power's authored event response
## @GenChain: [Response and owning stage's contract] -> (check selectors, scope, identity and operation parameters) -> [Load-time validation]
## @GenUnit: Return: First invalid field or empty text
## @Invariant: Authority: Response admission | LegalPath: Read the contract and validate operands through the configurable vocabulary | Never: Admit an unavailable identity or operation

const TRIGGER_IDENTITIES := ["none", "cycle", "round", "turn", "action", "damage"]


static func validation_error(reaction: BattleEventReaction) -> String:
	if reaction.id.strip_edges().is_empty() or reaction.display_name.strip_edges().is_empty():
		return "响应的本地 ID 或名称无效"
	var contract := Ctx_FactContractIndex.get_contract(reaction.event)
	if contract.is_empty():
		return "时点无效"
	if reaction.scope not in Ctx_FactContractIndex.scopes(contract):
		return "时点 %s 不提供作用范围 %s" % [reaction.event, reaction.scope]
	if reaction.scope == "target" and String(contract["target_field"]).is_empty():
		return "时点不提供目标作用域"
	if reaction.once_per not in TRIGGER_IDENTITIES:
		return "触发次数作用域无效"
	if reaction.once_per != "none" and not Ctx_FactContractIndex.provides_identity(contract, reaction.once_per):
		return "时点 %s 不提供限次身份 %s" % [reaction.event, reaction.once_per]
	var fields: Array = contract["fields"]
	if reaction.scope == "source" and "source" not in fields:
		return "时点不提供来源作用域"
	var valid_value := func(value): return Ctx_ConditionEvaluator.value_is_valid(value, fields)
	var valid_unit := func(value):
		if value in ["action.actor", "action.selected_target"]:
			return Ctx_FactContractIndex.provides_identity(contract, "action")
		return Ctx_ConditionEvaluator.unit_is_valid(value, fields)
	for condition in reaction.conditions:
		if condition.get("compare") not in Ctx_ConditionEvaluator.COMPARISONS:
			return "无效条件"
		if not valid_value.call(condition.get("left")) or not valid_value.call(condition.get("right")):
			return "条件引用了该时点不提供的字段"
	if reaction.operations.is_empty():
		return "响应至少包含一个操作"
	for operation in reaction.operations:
		var error := _operation_error(operation, contract, reaction.scope, valid_unit, valid_value)
		if not error.is_empty():
			return error
	return ""


static func _operation_error(operation: BattleOperationSpec, contract: Dictionary, scope: String,
		valid_unit: Callable, valid_value: Callable) -> String:
	if operation == null or operation.op not in contract["operations"]:
		return "操作在该时点不可用"
	var scopes: Array = contract["operations"][operation.op]
	if not scopes.is_empty() and scope not in scopes:
		return "操作 %s 在 %s 只允许作用范围 %s" % [operation.op, contract["event"], ", ".join(scopes)]
	if not Validate_Operation.parameters_are_valid(operation, valid_unit, valid_value):
		return "操作 %s 参数无效" % operation.op
	if operation.op == "apply_power":
		if operation.application != BattleOperationSpec.Application.AFTER_EFFECTS:
			return "响应在自身时点执行，施放前挂载时点只适用于 Skill"
		var definition := operation.referenced_resource as BattlePowerDefinition
		if definition.ownership == "action" and not Ctx_FactContractIndex.provides_identity(contract, "action"):
			return "操作 apply_power 在 %s 缺少行动上下文，无法挂载 ActionPower" % contract["event"]
	return ""
