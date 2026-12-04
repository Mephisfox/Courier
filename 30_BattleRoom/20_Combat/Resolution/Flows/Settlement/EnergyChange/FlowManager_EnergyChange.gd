class_name FlowManager_EnergyChange
extends EX_Frame
## @GenDomain: [30_BattleRoom][Combat][EnergyChange][Rev: 3] Link one actual energy write to its charge credit and fact delivery
## @GenChain: [Signed change and owner] -> (energy verdict, charge credit, optional synchronous fact) -> [EC_ActualChange]
## @GenUnit: Return: Actual energy and charge receipt including attempted zero and denied writes
## @Invariant: Authority: Resource-change order | LegalPath: Parent damage or payment may own delivery | Never: Credit from the requested amount

enum Delivery { BY_ENERGY_FLOW, BY_PARENT }

var run: BattleCandidate
var source: String
var recipient: String
var amount: int
var stage: String
var delivery: Delivery
var receipt: EC_ActualChange


static func task(candidate: BattleCandidate, issuer: String, target: String, delta: int, at_stage: String,
		fact_delivery: Delivery) -> EX_Frame:
	var frame := FlowManager_EnergyChange.new()
	frame.run = candidate
	frame.source = issuer
	frame.recipient = target
	frame.amount = delta
	frame.stage = at_stage
	frame.delivery = fact_delivery
	return frame.start(&"change_energy", frame._write)


func _write() -> void:
	var energy := Resolve_Energy.apply(run, recipient, amount)
	var charge := Resolve_Charge.add(run, recipient, Flow_EnergyConsequences.charge_credit(energy))
	receipt = EC_ActualChange.new(source, recipient, stage, energy, charge)
	if delivery == Delivery.BY_ENERGY_FLOW:
		var fact := Flow_EnergyConsequences.publish(run, receipt, "")
		if fact != null:
			call_child(FlowManager_PowerResponses.task(run, fact), _complete)
			return
	finish(receipt)


func _complete() -> void:
	finish(receipt)
