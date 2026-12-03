extends RefCounted
## @GenDomain: [40_Battle][Combat][Execution][Rev: 3] BattleResolver resolves one validated input and its immediate actions
## @GenChain: [Committed battle and intent] -> (advance action and turn flows) -> [Candidate checkpoint and chronological facts]
## @GenUnit: Return: Candidate plus facts | SafeOverflow: Reject invalid or non-terminating commands
## @Invariant: Authority: Resolution transaction boundary | LegalPath: Finish all pending actions before settling the turn | Never: Publish state or wait for playback

const Catalog := preload("res://100_Content/content_catalog.gd")
const SkillDef := preload("res://100_Content/skill_def.gd")
const ActionFlow := preload("res://40_Battle/30_Resolution/10_Flow/ActionFlow.gd")
const TurnFlow := preload("res://40_Battle/30_Resolution/10_Flow/TurnFlow.gd")
const Scheduler := preload("res://40_Battle/30_Resolution/ActionScheduler.gd")


static func eligible_actors(table: Dictionary) -> Array:
	return TurnFlow.eligible_actors(table)


static func skill_for(table: Dictionary, actor: String, slot: String) -> SkillDef:
	return ActionFlow.skill_for(table, actor, slot)


static func targets_for(table: Dictionary, actor: String, skill_id: String) -> Array:
	return ActionFlow.targets_for(table, actor, skill_id)


static func replacement_choices(table: Dictionary) -> Array:
	return TurnFlow.replacement_choices(table)


static func enemy_intent(table: Dictionary) -> Dictionary:
	if table["phase"] != "enemy" or not table["offer"].is_empty():
		return {}
	var encounter := Catalog.encounter(table["encounter"])
	var actor := "e:" + encounter.enemy_order[table["enemy_cursor"]]
	var unit: Dictionary = table["units"][actor]
	var skill := skill_for(table, actor, "skill_1")
	var target := ""
	var next_rng: int = table["rng"]
	if unit["definition"] == encounter.timer_unit:
		var ultimate := skill_for(table, actor, "ultimate")
		var opening := Catalog.skill(encounter.opening_skill)
		if int(table["boss_timer"]) == 0 and ActionFlow.can_pay(unit, ultimate):
			skill = ultimate
		elif table["round"] == 1 and ActionFlow.can_pay(unit, opening):
			skill = opening
			if TurnFlow.alive(table, table["opening_target"]):
				target = table["opening_target"]
		else:
			var second := skill_for(table, actor, "skill_2")
			if ActionFlow.can_pay(unit, second):
				skill = second
	if target.is_empty():
		var options := ActionFlow.targets(table, actor, skill)
		if options.is_empty():
			return {}
		var rng := RandomNumberGenerator.new()
		rng.state = next_rng
		target = options[rng.randi_range(0, options.size() - 1)]
		next_rng = rng.state
	return {"type": "enemy", "actor": actor, "skill": skill.id, "target": target, "rng_after": next_rng}


static func resolve(table: Dictionary, intent: Dictionary) -> Dictionary:
	var next := table.duplicate(true)
	var facts: Array[Dictionary] = []
	var queue: Array[Dictionary] = []
	var target: Variant = intent.get("target", "")
	if not target is String:
		return {"error": "目标无效"}
	var initial_allies := TurnFlow.living(table, "ally").size()
	var kind: Variant = intent.get("type")
	match kind:
		"replace":
			if target not in replacement_choices(table):
				return {"error": "该站位不能补位"}
			TurnFlow.replace(next, facts, queue, target)
		"skip_replacement":
			if table["offer"].is_empty():
				return {"error": "当前没有待处理的补位"}
			next["offer"] = []
		"shot", "enemy":
			var actor: Variant = intent.get("actor")
			var skill_id: Variant = intent.get("skill")
			if not actor is String or not skill_id is String:
				return {"error": "出手角色或技能无效"}
			var action := {"kind": kind, "actor": actor, "skill": skill_id, "target": target}
			if kind == "enemy":
				var expected := enemy_intent(table)
				if expected.is_empty() or actor != expected["actor"] or skill_id != expected["skill"] or target != expected["target"]:
					return {"error": "敌方行动已过期"}
				next["rng"] = expected["rng_after"]
			if not ActionFlow.can_start(next, action):
				return {"error": "当前角色、技能或目标不可用"}
			ActionFlow.run(next, facts, queue, action)
		_:
			return {"error": "未知战斗指令"}
	var error := Scheduler.drain(next, facts, queue)
	if not error.is_empty():
		return {"error": error}
	if TurnFlow.living(next, "ally").size() < initial_allies and not String(next["reserve"]).is_empty():
		next["offer"] = TurnFlow.fallen(next)
		facts.append({"kind": "replacement_open", "targets": next["offer"].duplicate()})
	TurnFlow.settle_window(next, facts)
	next["step"] = int(table["step"]) + 1
	facts.append({"kind": "window", "phase": next["phase"], "offer": next["offer"].duplicate()})
	return {"state": next, "facts": facts}
