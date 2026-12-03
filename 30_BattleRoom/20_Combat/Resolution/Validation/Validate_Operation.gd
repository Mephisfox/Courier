class_name Validate_Operation
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Validation][Rev: 1] Check operands of each operation at content admission
## @GenChain: [Operation and selectors allowed by the caller] -> (check parameter types, placement, references and distribution) -> [Admission result]
## @GenUnit: Return: Whether this operation is well formed
## @Invariant: Authority: Operation configuration | LegalPath: Consult the caller's offered selectors | Never: Read the current combat table

const SERIES := ["deal_damage", "restore_health", "change_energy"]
const ACTUAL_AMOUNTS := ["event.actual_damage", "event.actual_pose_damage", "event.actual_energy", "event.actual_healing"]


static func parameters_are_valid(spec: BattleOperationSpec, valid_unit: Callable, valid_value: Callable) -> bool:
	if spec == null or spec.segments < 1 or spec.distribution not in BattleOperationSpec.Distribution.values() \
			or spec.application not in BattleOperationSpec.Application.values() or spec.bounce_count < 0:
		return false
	if spec.op == "apply_power" and (spec.segments != 1 or spec.distribution not in [BattleOperationSpec.Distribution.NONE, BattleOperationSpec.Distribution.GROUP]):
		return false
	if spec.op not in SERIES and spec.op != "apply_power" and (spec.segments != 1 or spec.distribution != BattleOperationSpec.Distribution.NONE):
		return false
	if (spec.distribution == BattleOperationSpec.Distribution.BOUNCE) != (spec.bounce_count > 0):
		return false
	if spec.op != "apply_power" and spec.application != BattleOperationSpec.Application.AFTER_EFFECTS:
		return false
	if spec.op == "apply_power":
		if not spec.referenced_resource is BattlePowerDefinition:
			return false
		if spec.application == BattleOperationSpec.Application.BEFORE_UNTIL_ACTION_END:
			var definition := spec.referenced_resource as BattlePowerDefinition
			if not Resolve_ActionPowers.accepts_lifetime(definition) or not Validate_PowerContribution.accepts(definition, "action"):
				return false
	elif spec.op == "request_action":
		if not spec.referenced_resource is BattleSkill or (spec.referenced_resource as BattleSkill).is_ultimate():
			return false
	elif spec.referenced_resource != null:
		return false
	if spec.op != "change_count" and not valid_unit.call(spec.target):
		return false
	var args := spec.arguments
	match spec.op:
		"deal_damage":
			if not _only(args, ["confirms_hit", "power_percent", "pose_damage", "splash_power_percent", "splash_pose_damage"]):
				return false
			if not args.get("confirms_hit", true) is bool:
				return false
			for key in ["power_percent", "pose_damage", "splash_power_percent", "splash_pose_damage"]:
				if not args.get(key, 0) is int or args.get(key, 0) < 0:
					return false
			return _splash_valid(spec, ["splash_power_percent", "splash_pose_damage"])
		"restore_health":
			if not _only(args, ["power_percent", "splash_power_percent"]) or not _splash_valid(spec, ["splash_power_percent"]):
				return false
			for value in args.values():
				if not value is int or value < 0:
					return false
			return args.has("power_percent")
		"change_energy":
			var amount: Variant = args.get("amount")
			return args.size() == 1 and (amount is int or (amount in ACTUAL_AMOUNTS and valid_value.call(amount)))
		"apply_power", "request_action", "request_turn", "refill_energy":
			return args.is_empty()
		"ensure_charge":
			return args.size() == 1 and args.get("amount") is int and args.amount >= 0 and args.amount <= BattleResourceScale.MAX_CHARGE
		"change_count":
			return spec.target.is_empty() and args.size() == 1 and args.get("amount") is int
		"request_damage":
			return _only(args, ["source", "power_percent", "per_layer"]) and valid_unit.call(args.get("source", "power.holder")) \
				and args.get("power_percent") is int and args.power_percent >= 0 and args.get("per_layer", false) is bool
	return false


static func _only(args: Dictionary, names: Array) -> bool:
	for key in args:
		if key not in names:
			return false
	return true


static func _splash_valid(spec: BattleOperationSpec, flank_fields: Array) -> bool:
	for field: String in flank_fields:
		if spec.arguments.has(field) != (spec.distribution == BattleOperationSpec.Distribution.SPLASH):
			return false
	return true
