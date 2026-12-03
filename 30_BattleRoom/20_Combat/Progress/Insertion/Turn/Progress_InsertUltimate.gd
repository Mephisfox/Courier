class_name Progress_InsertUltimate
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][TurnInsertion][Rev: 9] Recheck the bound target and execute an admitted ultimate in the caster's separate turn
## @GenChain: [Accepted ultimate] -> (open inserted Turn, recheck target, settle cast and follow-ups, consume successful counter) -> [Inserted playback or resumed parent]
## @GenUnit: Return: Inserted action identity or reason to discard the attempt
## @Invariant: Authority: Enter and exit the identified inserted turn | LegalPath: Use the shared action chain inside the inserted identity | Never: Overwrite the paused regular turn

const STAGE := "ultimate_insertion"

var _admission: Progress_AdmitSkillAction


func _init(admission: Progress_AdmitSkillAction) -> void:
	_admission = admission


func execute(context: BattleCandidate, request: Dictionary) -> Dictionary:
	var table := context.table
	var actor: String = request["actor"]
	var resumes: String = BattleTurnState.turn_id(table)
	BattleTurnState.start_inserted(table, actor)
	var inserted := BattleTurnState.active(table)
	inserted["request_id"] = request.request_id
	context.record(STAGE, "ultimate_inserted", {"actor": actor, "resume_turn_id": resumes,
		"request": request, "request_id": request.get("request_id", "")})
	Progress_Turn.open(context)
	if not context.failure.is_empty():
		return {"error": context.failure}
	context.begin_action(request)
	var checked := _admission.check_active(context)
	var action := context.action
	if not checked["error"].is_empty():
		context.end_action()
		context.record(STAGE, "ultimate_rejected", {"request": request, "request_id": request.request_id,
			"reason": checked.error, "after_prepare": true})
		finish(context, inserted.id)
		return {"error": context.failure, "action_id": ""}
	var settled := BattleResolution.cast_skill(context, CS_AdmittedCast.new(action))
	Progress_ScheduleRequestedTurns.receive(context, settled)
	if not context.failure.is_empty():
		return {"error": context.failure}
	if request.has("counter_source"):
		UltimateCounter.consume(context, request, action.id)
	return {"error": "", "action_id": action.id}


func finish(context: BattleCandidate, turn_id: String) -> void:
	var ended := BattleTurnState.active(context.table)
	if ended.get("kind") != BattleTurnState.INSERTED or ended.get("id") != turn_id:
		context.failure = "插入回合与待结束的回合身份不符"
		return
	Progress_Turn.finish(context, "ultimate")
	if not context.failure.is_empty():
		return
	context.table["insert_turns"].pop_back()
	context.record(STAGE, "ultimate_resumed", {
		"inserted_turn_id": ended.id, "request_id": ended.request_id, "resume_turn_id": BattleTurnState.turn_id(context.table),
	})
