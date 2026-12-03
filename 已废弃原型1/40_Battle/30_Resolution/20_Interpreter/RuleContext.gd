extends RefCounted
## @GenDomain: [40_Battle][Combat][Context][Rev: 1] RuleContext resolves selectors against the active event and instance
## @GenChain: [Event fields and rule owner] -> (read selector) -> [Current scalar used by a condition or operation]
## @GenUnit: Return: Value in the current candidate state
## @Invariant: Authority: Selector resolution | LegalPath: Read only fields declared by RuleSchema | Never: Capture stale owner state for later callbacks


static func read(value: Variant, event: Dictionary, table: Dictionary, owner: String, rule_id: String) -> Variant:
	if not value is String:
		return value
	if value.begins_with("event."):
		return event.get(value.trim_prefix("event."))
	var unit: Dictionary = table["units"][owner]
	match value:
		"battle.round": return table["round"]
		"rule.owner": return owner
		"rule.owner_side": return unit["side"]
		"rule.count": return unit["rules"][rule_id]
		"rule.binding.target": return unit["bindings"].get(rule_id, {}).get("target", "")
		"rule.binding.round": return unit["bindings"].get(rule_id, {}).get("round", -1)
	return value


static func matches(condition: Dictionary, event: Dictionary, table: Dictionary, owner: String, rule_id: String) -> bool:
	var left: Variant = read(condition["left"], event, table, owner, rule_id)
	var right: Variant = read(condition["right"], event, table, owner, rule_id)
	match condition["compare"]:
		"eq": return left == right
		"ne": return left != right
	if not left is int or not right is int:
		return false
	match condition["compare"]:
		"gt": return left > right
		"gte": return left >= right
		"lt": return left < right
		"lte": return left <= right
	return false
