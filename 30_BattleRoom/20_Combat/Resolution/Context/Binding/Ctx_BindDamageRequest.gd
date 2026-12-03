class_name Ctx_BindDamageRequest
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Operation][Rev: 1] Bind attack and energy coefficients for one requested hit
## @GenChain: [Bound word and concrete visit] -> (bind the configured coefficient, contact and optional skill) -> [Damage request]
## @GenUnit: Return: DD_Request for this recipient
## @Invariant: Authority: Configured hit operands | LegalPath: Use this visit's role and enclosing action | Never: Read attack, defense or actual damage


static func bind(run: BattleCandidate, effect: ES_BoundEffect, target: String,
		flank: bool, index: int) -> DD_Request:
	var args := effect.spec.operands()
	var coefficient: int = args.get("splash_power_percent" if flank else "power_percent", 100)
	var pose: int = args.get("splash_pose_damage" if flank else "pose_damage", 0)
	var skill := run.action.skill if run.action != null else ""
	var selected := run.action.selected_target if run.action != null else ""
	return DD_Request.new(effect.source, target, coefficient, pose, args.get("confirms_hit", true),
		skill, index, selected, effect.origin)
