class_name Resolve_InstallPower
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Rule][Rev: 1] Admit a Power application and write its selected mount
## @GenChain: [Bound parties, definition and observed immunities] -> (check holder and lifetime, apply) -> [PL_Application]
## @GenUnit: Return: Mounted instance or rejection
## @Invariant: Authority: Application admission and write | LegalPath: Install in the definition’s lifetime store | Never: Apply when the target is unavailable

static func apply(run: BattleCandidate, source: String, recipient: String, definition: BattlePowerDefinition,
		stage: String, temporary: bool, immunity: Array[Dictionary]) -> PL_Application:
	if not BattleUnitState.alive(run.table, recipient):
		return PL_Application.new("target_defeated_or_missing", definition.tags, [])
	var owned_by_action := temporary or definition.ownership == "action"
	if owned_by_action and run.action == null:
		return PL_Application.new("action_scope_unavailable", definition.tags, [])
	if not immunity.is_empty():
		return PL_Application.new("power_application_immune", definition.tags, immunity)
	var attachment: Dictionary
	if owned_by_action:
		attachment = Resolve_ActionPowers.attach(run, recipient, source, definition, stage)
	else:
		attachment = Resolve_AttachUnitPower.attach(run, recipient, source, definition, stage)
	return PL_Application.new("", definition.tags, immunity, attachment)
