class_name EnemyActionPattern
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][EnemyActionSelection][Rev: 11] Propose a regular enemy intent and choose seeded targets for automatic casts
## @GenChain: [Current opportunity, legal options and room RNG] -> (choose using a local RNG copy) -> [Enemy intent, selection reasons and proposed RNG]
## @GenUnit: Return: Available choice or empty proposal
## @Invariant: Authority: Enemy skill and target selection | LegalPath: Use the same function for preview and submission | Never: Write the table or advance the cursor

var _options: BattleEnemyActionOptions


func _init(options: BattleEnemyActionOptions) -> void:
	_options = options


func preview(table: Dictionary, opportunity: BattleWindow) -> Dictionary:
	if opportunity.kind != "action" or opportunity.side != "enemy" or opportunity.actors.size() != 1:
		return {}
	var actor: String = opportunity.actors[0]
	var choices := _options.legal_choices(table, actor)
	if choices.is_empty():
		return {}
	return _proposal(table, opportunity, actor, choices[0])


func _proposal(table: Dictionary, opportunity: BattleWindow, actor: String, choice: Dictionary) -> Dictionary:
	var pick := choose_target(table, choice.targets)
	var intent := BattleIntent.action(opportunity, actor, choice.skill.id, pick.target, "enemy_ai")
	return {"intent": intent, "rng_after": pick.rng_after, "skill_reason": choice.reason, "target_reason": "seeded_target"}


static func choose_target(table: Dictionary, targets: Array) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.state = table["rng"]
	var target: String = targets[rng.randi_range(0, targets.size() - 1)]
	return {"target": target, "rng_after": rng.state}
