extends RefCounted
## @GenDomain: [40_Battle][Combat][Operation][Rev: 1] ResourceOperations applies resource boundaries
## @GenChain: [Candidate unit and requested change] -> (clamp energy and account for charge) -> [Actual change and resource fact]
## @GenUnit: Return: Actual applied energy delta
## @Invariant: Authority: Energy and charge arithmetic | LegalPath: Mutate only the supplied candidate unit | Never: Read the presentation state

const State := preload("res://40_Battle/20_State/BattleState.gd")


static func change_energy(unit: Dictionary, delta: int) -> int:
	var before := int(unit["energy"])
	var after := clampi(before + delta, 0, State.MAX_ENERGY)
	var actual := after - before
	unit["energy"] = after
	unit["charge"] = mini(State.MAX_CHARGE, int(unit["charge"]) + absi(actual))
	return actual


static func record(facts: Array[Dictionary], unit: Dictionary) -> void:
	facts.append({"kind": "resources", "target": unit["id"], "energy": unit["energy"], "charge": unit["charge"]})
