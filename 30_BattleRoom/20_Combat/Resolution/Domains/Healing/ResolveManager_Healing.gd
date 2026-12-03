class_name ResolveManager_Healing
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Composition][Rev: 1] Pass admitted healing inputs from openings to the write
## @GenChain: [Bound healing] -> (admit, read attack and recipient, write) -> [Actual healing]
## @GenUnit: Return: RH_ActualHealing
## @Invariant: Authority: Order of healing inputs and commit | LegalPath: Read each input once and pass it to the formula | Never: Interpret HP or contributions

static func apply(run: BattleCandidate, source: String, recipient: String, power_percent: int) -> RH_ActualHealing:
	if not Resolve_Healing.available(run, recipient):
		return RH_ActualHealing.new(source, recipient, 0, 0, [], "target_unavailable")
	var attack := Resolve_Healing.attack(run, source)
	var received := Hook_HealingReceived.multipliers(run, recipient)
	return Resolve_Healing.write(run, source, recipient, power_percent, attack, received)
