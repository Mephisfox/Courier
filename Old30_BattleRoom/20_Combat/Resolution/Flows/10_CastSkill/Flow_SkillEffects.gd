class_name Flow_SkillEffects
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][SkillUse][Rev: 1] Select an authored effect at its declared cast timing
## @GenChain: [Active cast, skill and timing] -> (read matching authored positions and bind origin) -> [Bound operation]
## @GenUnit: Return: Ordered effect indices and one bound operation at its visit
## @Invariant: Authority: Skill effect placement | LegalPath: Read the skill's declarations at the open point | Never: Run the configured word here

enum Point { BEFORE_EFFECTS, EFFECTS, AFTER_EFFECTS, TURN_REQUESTS }


static func indices(skill: BattleSkill, point: Point) -> PackedInt32Array:
	var matched := PackedInt32Array()
	for index in skill.effects.size():
		if _point(skill.effects[index]) == point:
			matched.append(index)
	return matched


static func bind(run: BattleCandidate, skill: BattleSkill, index: int, point: Point) -> ES_BoundEffect:
	var spec := skill.effects[index]
	var origin := {"kind": "skill", "skill_id": skill.id, "skill_path": skill.resource_path,
		"action_id": run.action.id, "effect_index": index + 1}
	run.record("action_effect", "skill_effect_started", origin.merged({"operation": spec.op,
		"target": spec.target, "phase": Point.find_key(point), "selected_target": run.action.selected_target}))
	return Ctx_BindEffect.from_skill(spec, run.action, origin, "action_effect")


static func _point(spec: BattleOperationSpec) -> Point:
	match spec.op:
		"apply_power":
			return Point.AFTER_EFFECTS if spec.application == BattleOperationSpec.Application.AFTER_EFFECTS else Point.BEFORE_EFFECTS
		"request_turn":
			return Point.TURN_REQUESTS
	return Point.EFFECTS
