class_name FlowManager_DerivedActions
extends EX_Frame
## @GenDomain: [30_BattleRoom][Combat][Execution][Rev: 3] Take one deferred skill at a time at the enclosing delivery boundary
## @GenChain: [Ready boundary] -> (dequeue, recheck now, await the cast, take next) -> [Parent settlement]
## @GenUnit: Return: Delivery complete or candidate failure
## @Invariant: Authority: Deferred FIFO at delivery | LegalPath: Settle each accepted child before taking another | Never: Authorize the cost at submission

var run: BattleCandidate
var order := 0


static func task(candidate: BattleCandidate) -> EX_Frame:
	var frame := FlowManager_DerivedActions.new()
	frame.run = candidate
	return frame.start(&"follow_ups", frame._take_next)


func _take_next() -> void:
	var request := run.execution.next_action(run)
	if request == null:
		finish()
		return
	if not Flow_RecheckSkill.begin(run, request):
		finish()
		return
	order += 1
	if not Flow_RecheckSkill.admitted(run, request, order):
		run.end_action()
		advance(_take_next)
		return
	var cast := CS_AdmittedCast.new(run.action)
	call_child(FlowManager_CastSkill.task(run, cast, false), _take_next)
