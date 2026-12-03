class_name Progress_AdmitSkillAction
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Action][Rev: 2] Read legal automatic targets and validate skills at their admission point
## @GenChain: [Candidate, request and current Turn] -> (bind identity, check current skill use and price) -> [Active action with accepted operands or a reason]
## @GenUnit: Return: Admission decision or current reservation error
## @Invariant: Authority: Outer skill admission | LegalPath: Record regular and enemy choices in their actual scope | Never: Pay the cost or advance a window

var _validator: SkillActionValidator


func _init(validator: SkillActionValidator) -> void:
	_validator = validator


func check_reservation(table: Dictionary, request: Dictionary) -> Dictionary:
	return _validator.check_start(table, Ctx_ActionInstance.new("", "", request))


func check_active(context: BattleCandidate) -> Dictionary:
	var checked := _validator.check_start(context.table, context.action)
	if checked.error.is_empty():
		context.action.payment = checked.payment
	return checked


func automatic_targets(context: BattleCandidate, actor: String, skill: BattleSkill) -> Array:
	if not BattleFormation.seated(context.table, actor) or not BattleUnitState.alive(context.table, actor):
		return []
	return _validator.skill_options(context.table, actor, skill).targets


func regular(context: BattleCandidate, window: BattleWindow, intent: BattleIntent, enemy_pattern: EnemyActionPattern) -> String:
	var enemy := window.side == "enemy"
	var request := {"kind": "enemy" if enemy else "shot", "actor": intent.actor,
		"skill": intent.skill, "selected_target": intent.selected_target}
	var actor_allowed := intent.actor in window.actors
	if actor_allowed:
		BattleTurnState.activate_actor(context.table, intent.actor)
	context.begin_action(request)
	var checked := check_active(context) if actor_allowed else {"error": "actor_ineligible"}
	var reason: String = checked["error"]
	if reason.is_empty() and not BattleTurnState.can_choose(context.table, intent.actor, context.catalog.skill(intent.skill)):
		reason = "skill_unavailable_in_turn"
	var proposal: Dictionary
	if enemy and reason.is_empty():
		proposal = enemy_pattern.preview(context.table, window)
		var expected: BattleIntent = proposal.get("intent")
		if expected == null or [intent.actor, intent.skill, intent.selected_target] != [expected.actor, expected.skill, expected.selected_target]:
			reason = "enemy_intent_mismatch"
		if expected != null:
			context.record("enemy_action_selection", "enemy_intent_selected", {"intent": expected.to_dictionary(),
				"skill_reason": proposal.skill_reason, "target_reason": proposal.target_reason,
				"rng_after": proposal.rng_after})
	var validation_record := {"action": request, "accepted": reason.is_empty(), "reason": reason}
	if checked.has("payment"):
		validation_record["payment"] = checked["payment"]
	context.record(SkillActionValidator.STAGE, "action_checked", validation_record)
	if not reason.is_empty():
		context.end_action()
		return "敌方行动已过期" if enemy else "当前角色、技能或目标不可用"
	if enemy:
		context.table["rng"] = proposal.rng_after
	return ""
