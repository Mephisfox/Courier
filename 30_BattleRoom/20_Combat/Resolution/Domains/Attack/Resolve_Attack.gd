class_name Resolve_Attack
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][AttackFormula][Rev: 2] Read attack for healing and scale the attack of one hit
## @GenChain: [Source and coefficient] -> (read effective attack and scale damage) -> [Attack result]
## @GenUnit: Return: Healing input or raw damage with its sources
## @Invariant: Authority: Raw attack formula | LegalPath: Sample attack at the consuming opening | Never: Write Power charges

static var OPENING: Dictionary = {
	"event": "read_attack", "target": "power.holder", "combine": "state",
	"operations": {"modify_attack": {"implementation": OpStat_ModifyAttack, "spending": ["none"]}},
}


static func for_heal(run: BattleCandidate, source: String) -> RH_AttackInput:
	return RH_AttackInput.new(Ctx_ReadAttributes.attribute(run, source, "base_attack", OPENING))


static func for_hit(run: BattleCandidate, damage: DD_HitIdentity) -> DD_Attack:
	var reading: Dictionary = {}
	var amount := 0
	if damage.request.power_percent > 0:
		reading = Ctx_ReadAttributes.attribute(run, damage.request.source, "base_attack", OPENING)
		amount = roundi(float(int(reading.value) * damage.request.power_percent) / 100.0)
	var attack := DD_Attack.new(reading, amount)
	run.record("damage_inputs", "damage_inputs_prepared", damage.request_fields().merged(attack.fields()).merged({
		"base_damage": amount, "base_pose_damage": damage.request.pose_damage}))
	return attack
