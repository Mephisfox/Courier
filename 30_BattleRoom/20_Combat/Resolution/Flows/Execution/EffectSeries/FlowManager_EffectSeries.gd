class_name FlowManager_EffectSeries
extends EX_Frame
## @GenDomain: [30_BattleRoom][Combat][Execution][Rev: 2] Advance segments and recipients after the completed child returns
## @GenChain: [Bound effect] -> (open segment, visit one recipient, await issued task) -> [Completed series]
## @GenUnit: Return: Operation evidence after the enclosing source is restored
## @Invariant: Authority: Visit cursor | LegalPath: Issue the implementation bound at the real opening | Never: Dispatch by verb name

var run: BattleCandidate
var effect: ES_BoundEffect
var report: Flow_EffectReport
var targets: Flow_EffectTargets
var visit: Flow_EffectTargets.Visit
var segment := 0
var sequence := 0


static func task(candidate: BattleCandidate, bound: ES_BoundEffect) -> EX_Frame:
	var frame := FlowManager_EffectSeries.new()
	frame.run = candidate
	frame.effect = bound
	return frame.start(&"effect_series", frame.begin)


func begin() -> void:
	report = Flow_EffectReport.new(run, effect)
	if effect.skip_reason.is_empty():
		advance(next_segment)
	else:
		complete_series()


func next_segment() -> void:
	segment += 1
	if segment > effect.spec.segments:
		complete_series()
		return
	targets = Flow_EffectTargets.new(run, effect)
	advance(next_visit)


func next_visit() -> void:
	visit = targets.next(run)
	if visit == null:
		advance(next_segment)
		return
	sequence += 1
	report.enter_visit(run, segment, visit, sequence)
	if not visit.available:
		report.leave_visit(run, segment, visit, {"reason": "target_unavailable"})
		advance(next_visit)
		return
	call_child(effect.implementation.issue(run, effect, visit.recipient, visit.flank, sequence), visit_settled)


func visit_settled() -> void:
	var fields: Dictionary
	if returned is Dictionary:
		fields = returned
	elif returned is DD_HitIdentity:
		fields = {"damage_id": returned.id}
	elif returned == null:
		fields = {"reason": "target_unavailable"}
	else:
		fields = returned.fields()
	report.leave_visit(run, segment, visit, fields)
	advance(next_visit)


func complete_series() -> void:
	finish(report.finish(run))
	report = null


func leave() -> void:
	if report != null:
		report.finish(run)
	super.leave()
