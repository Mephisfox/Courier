class_name ProgressManager_RegularAction
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Composition][Rev: 1] Settle an ordinary choice and open its playback window
## @GenChain: [Player or enemy choice] -> (admit, cast, mark the personal Turn and open playback) -> [Window or failure]
## @GenUnit: Return: Admission error or settled candidate
## @Invariant: Authority: Regular action order | LegalPath: Mark skill use after the cast returns | Never: Spend resources during admission

var _admission: Progress_AdmitSkillAction
var _enemy: EnemyActionPattern


func _init(admission: Progress_AdmitSkillAction, enemy: EnemyActionPattern) -> void:
	_admission = admission
	_enemy = enemy


func execute(context: BattleCandidate, window: BattleWindow, intent: BattleIntent) -> String:
	var error := _admission.regular(context, window, intent, _enemy)
	if not error.is_empty():
		return error
	var action := context.action
	var turn := BattleTurnState.for_actor(context.table, action.actor)
	var skill := context.catalog.skill(action.skill)
	var settled := BattleResolution.cast_skill(context, CS_AdmittedCast.new(action))
	Progress_ScheduleRequestedTurns.receive(context, settled)
	if not context.failure.is_empty():
		return context.failure
	Progress_Turn.mark_regular_skill(turn, skill)
	ProgressManager_Insertions.open_playback(context, action.id)
	return ""
