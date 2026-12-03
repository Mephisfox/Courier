class_name FlowManager_RestoreHealth
extends EX_Frame
## @GenDomain: [30_BattleRoom][Combat][RestoreHealth][Rev: 2] Compose the attack read, actual healing and synchronous response of one visit
## @GenChain: [Bound healing] -> (read attack, write HP, mark uses, deliver a positive fact) -> [RH_ActualHealing]
## @GenUnit: Return: Healing receipt after responses complete
## @Invariant: Authority: Healing cross-domain order | LegalPath: Hand the named attack input to the receiving domain | Never: Recalculate recovery

var run: BattleCandidate
var source: String
var recipient: String
var percent: int
var stage: String
var receipt: RH_ActualHealing


static func task(candidate: BattleCandidate, issuer: String, target: String, coefficient: int, at_stage: String) -> EX_Frame:
	var frame := FlowManager_RestoreHealth.new()
	frame.run = candidate
	frame.source = issuer
	frame.recipient = target
	frame.percent = coefficient
	frame.stage = at_stage
	return frame.start(&"restore_health", frame._restore)


func _restore() -> void:
	if not BattleUnitState.alive(run.table, recipient):
		finish(RH_ActualHealing.new(source, recipient, 0, 0, [], "target_unavailable"))
		return
	var attack := Resolve_Attack.for_heal(run, source)
	receipt = Resolve_Healing.write(run, source, recipient, percent, attack)
	Resolve_ConsumePower.mark_action_uses(run, source, receipt.adopted, stage)
	var fact := Flow_HealingFact.publish(run, receipt)
	if fact == null:
		finish(receipt)
	else:
		call_child(FlowManager_PowerResponses.task(run, fact), _complete)


func _complete() -> void:
	finish(receipt)
