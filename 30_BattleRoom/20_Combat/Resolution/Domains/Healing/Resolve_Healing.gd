class_name Resolve_Healing
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Rule][Rev: 2] Restore HP from effective attack and received-healing modifiers
## @GenChain: [Attack, multipliers and current missing HP] -> (round, clamp and write) -> [RH_ActualHealing]
## @GenUnit: Return: Actual recovery
## @Invariant: Authority: Healing formula and HP write | LegalPath: Cap recovery at missing HP | Never: Spend a mounted modifier

static var OPENING: Dictionary = {
	"event": "healing_received", "target": "power.holder", "combine": "factor",
	"operations": {"modify_healing_received": {"implementation": OpStat_ModifyHealingReceived, "spending": ["none"]}},
}


static func write(run: BattleCandidate, source: String, recipient: String, power_percent: int,
		attack: RH_AttackInput) -> RH_ActualHealing:
	var multipliers := Ctx_ReadPowerContributions.by_layer(
		Ctx_ReadPowerContributions.at_opening(run, recipient, run.current_action_id(), OPENING))
	var unit: Dictionary = run.table.units[recipient]
	var hp: int = unit.hp
	var missing: int = unit.max_hp - hp
	var actual := _restored(attack.value, power_percent, multipliers, missing)
	unit.hp = hp + actual
	var receipt := RH_ActualHealing.new(source, recipient, hp, unit.hp)
	run.record("healing", "healing_calculated", receipt.fields().merged({"source": source,
		"recipient": recipient, "attack": attack.reading, "coefficient_percent": power_percent, "multipliers": multipliers}))
	return receipt


static func _restored(attack_value: int, percent: int, multipliers: Array[Dictionary], missing: int) -> int:
	var received_percent := 100
	for contribution in multipliers:
		received_percent += int(contribution.value) - 100
	var amount := float(attack_value) * percent * maxi(0, received_percent) / 10000.0
	return mini(missing, roundi(amount))
