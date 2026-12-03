class_name Validate_PowerContribution
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Schema][Rev: 8] Admit authored Power contributions against the openings declared by their consuming rules
## @GenChain: [Value key, payload and attachment policy] -> (resolve producer declaration, validate lifetime, operands and exposed fields) -> [Admitted Power definition]
## @GenUnit: Return: True when every configured contribution is legal for this attachment
## @Invariant: Authority: Admission of the contribution vocabulary | LegalPath: Read producer-owned openings at catalog load | Never: Decide how to adopt or spend a contribution

const OPENINGS := [Hook_DamageTaken.CONTRIBUTIONS, Hook_Allocation.CONTRIBUTIONS,
	Ctx_ReadAttributes.CONTRIBUTIONS, Hook_HealingReceived.CONTRIBUTIONS, Hook_EnergyRecovery.CONTRIBUTIONS,
	Hook_PowerImmunity.CONTRIBUTIONS, SkillActionValidator.CONTRIBUTIONS]


static func accepts(definition: BattlePowerDefinition, ownership: String) -> bool:
	for key: Variant in definition.values:
		var opening := _opening(key)
		if opening.is_empty() or ownership not in opening.get("ownership", ["unit", "action"]) \
				or definition.use_scope not in opening.get("use_scopes", ["none"]):
			return false
		var value: Variant = definition.values[key]
		if value is Dictionary:
			if value.size() != 2 or not value.has("value") or not value.get("conditions") is Array:
				return false
			var fields: Array = opening.get("fields", [])
			for condition: Variant in value.conditions:
				if not condition is Dictionary or condition.get("compare") not in Ctx_ConditionEvaluator.COMPARISONS \
						or not Ctx_ConditionEvaluator.value_is_valid(condition.get("left"), fields) \
						or not Ctx_ConditionEvaluator.value_is_valid(condition.get("right"), fields):
					return false
			value = value.value
		if not _valid_operand(value, opening):
			return false
	return true


static func _opening(key: Variant) -> Dictionary:
	for declarations: Dictionary in OPENINGS:
		if declarations.has(key):
			return declarations[key]
	return {}


static func _valid_operand(value: Variant, opening: Dictionary) -> bool:
	match opening.type:
		TYPE_INT:
			return value is int and value >= opening.get("min", value) and value <= opening.get("max", value)
		TYPE_BOOL:
			return value is bool and value
		TYPE_PACKED_STRING_ARRAY:
			return (value is Array or value is PackedStringArray) and not value.is_empty() and valid_tags(value)
	return false


static func valid_tags(tags: Variant) -> bool:
	var seen := {}
	for tag: Variant in tags:
		if not tag is String or tag.strip_edges().is_empty() or seen.has(tag):
			return false
		seen[tag] = true
	return true
