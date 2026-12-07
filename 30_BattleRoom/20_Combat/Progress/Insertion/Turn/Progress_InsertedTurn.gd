class_name Progress_InsertedTurn
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][TurnInsertion][Rev: 10] Consume entry and settle one skill chosen in the actor's inserted Turn
## @GenChain: [Eligible request] -> (enter, pay, prepare, await the player or choose a counter skill) -> [One cast and playback or an empty Finish]
## @GenUnit: Return: Open actor window, insertion playback or resumed parent
## @Invariant: Authority: Enter and exit the identified inserted turn | LegalPath: Use the shared action chain inside the inserted identity | Never: Overwrite the paused regular turn

const STAGE := "turn_insertion"

var _admission: Progress_AdmitSkillAction


func _init(admission: Progress_AdmitSkillAction) -> void:
	_admission = admission


func entry_error(context: BattleCandidate, request: Dictionary) -> String:
	var table := context.table
	var actor: String = request.actor
	if not BattleFormation.seated(table, actor) or not BattleUnitState.alive(table, actor):
		return "actor_unavailable"
	var unit: Dictionary = table.units[actor]
	if request.has("counter_source"):
		var counter: Dictionary = unit.get("ultimate_counter", {})
		if unit.insertion_mode != "counter" or counter.get("remaining", -1) != 0 \
				or request.counter_source.is_empty() or counter.ready_source != request.counter_source:
			return "counter_not_ready"
	elif unit.side != "ally" or not BattleUnitState.charge_ready(unit):
		return "charge_not_ready"
	return ""


func enter(context: BattleCandidate, request: Dictionary) -> void:
	var table := context.table
	var actor: String = request["actor"]
	var resumes: String = BattleTurnState.turn_id(table)
	BattleTurnState.start_inserted(table, actor)
	var inserted := BattleTurnState.active(table)
	inserted["request_id"] = request.request_id
	if request.has("counter_source"):
		inserted["counter_source"] = request.counter_source.duplicate(true)
	context.record(STAGE, "insertion_inserted", {"actor": actor, "resume_turn_id": resumes,
		"request": request, "request_id": request.request_id, "inserted_turn_id": inserted.id})
	if inserted.has("counter_source"):
		UltimateCounter.consume(context, request, inserted.id)
	else:
		var cost: int = table.units[actor].max_charge
		var spent := Resolve_Charge.change(context, actor, -cost, STAGE)
		if spent.actual != -cost:
			context.failure = "充能插入未能支付满槽"
			return
		context.record(STAGE, "insertion_charge_paid", {"actor": actor, "request_id": request.request_id,
			"entered_turn_id": inserted.id, "before": spent.before, "after": spent.after})
	var definition := context.catalog.unit(table.units[actor].definition)
	if definition.inserted_turn_power != null:
		var application := Resolve_InstallPower.apply(context, actor, actor, definition.inserted_turn_power, STAGE)
		if not application.reason.is_empty():
			context.failure = application.reason
			return
	Progress_Turn.open(context)


## Called after Prepare and whenever control returns to this open Turn.
## True hands the player a choice or hands the fixed skill to playback.
func advance_open(context: BattleCandidate) -> bool:
	var table := context.table
	var turn := BattleTurnState.active(table)
	var actor: String = turn.actor
	var fixed: BattleSkill
	if turn.has("counter_source"):
		fixed = context.catalog.unit(table.units[actor].definition).counter_skill
	var reason: String
	if not BattleFormation.seated(table, actor) or not BattleUnitState.alive(table, actor):
		reason = "actor_unavailable"
	elif BattleFormation.opponents(table, actor).is_empty():
		reason = "target_ineligible"
	elif turn.has("counter_source"):
		var option := _admission.eligibility.skill_options(table, actor, fixed)
		reason = option.reason
		if reason.is_empty():
			var pick := EnemyActionPattern.choose_target(table, option.targets)
			reason = _cast(context, turn, fixed.id, pick.target, pick)
			if not context.failure.is_empty():
				return false
			if reason.is_empty():
				return true
	else:
		return true
	context.record(STAGE, "insertion_no_action", {"actor": actor, "request_id": turn.request_id,
		"entered_turn_id": turn.id, "skill": fixed.id if fixed != null else "", "reason": reason})
	finish(context, turn.id)
	return false


func choose(context: BattleCandidate, intent: BattleIntent) -> String:
	var turn := BattleTurnState.active(context.table)
	if turn.get("kind") != BattleTurnState.INSERTED or turn.status != BattleTurnState.OPEN \
			or turn.has("counter_source") or turn.actor != intent.actor or turn.id != intent.turn_id \
			or intent.decision_source != "player":
		return "当前插入回合不能由该角色选招"
	return _cast(context, turn, intent.skill, intent.selected_target)


func _cast(context: BattleCandidate, turn: Dictionary, skill: String, target: String, target_draw: Dictionary = {}) -> String:
	var request := {"kind": "insertion", "actor": turn.actor, "skill": skill,
		"selected_target": target, "request_id": turn.request_id}
	if turn.has("counter_source"):
		request["counter_source"] = turn.counter_source
	context.begin_action(request)
	var checked := _admission.check_active(context)
	var action := context.action
	context.record(SkillActionValidator.STAGE, "action_checked", {"action": request, "request_id": turn.request_id,
		"accepted": checked.error.is_empty(), "reason": checked.error, "payment": checked.get("payment", {})})
	if not checked.error.is_empty():
		context.end_action()
		return "当前插入者、技能或目标不可用"
	if not target_draw.is_empty():
		context.table.rng = target_draw.rng_after
	var settled := BattleResolution.cast_skill(context, CS_AdmittedCast.new(action))
	Progress_ScheduleRequestedTurns.receive(context, settled)
	if not context.failure.is_empty():
		return context.failure
	turn.status = BattleTurnState.FINISH
	ProgressManager_Insertions.open_playback(context, action.id)
	return ""


func finish(context: BattleCandidate, turn_id: String) -> void:
	var ended := BattleTurnState.active(context.table)
	if ended.get("kind") != BattleTurnState.INSERTED or ended.get("id") != turn_id:
		context.failure = "插入回合与待结束的回合身份不符"
		return
	Progress_Turn.finish(context, "insertion")
	if not context.failure.is_empty():
		return
	context.table["insert_turns"].pop_back()
	context.record(STAGE, "insertion_resumed", {
		"inserted_turn_id": ended.id, "request_id": ended.request_id, "resume_turn_id": BattleTurnState.turn_id(context.table),
	})
