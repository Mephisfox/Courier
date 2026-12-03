class_name PlayerTargetSelection
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Interaction][Rev: 7] Prepare one player skill and remember primary targets per caster
## @GenChain: [Published opportunity, skill ID, target mode, ordered targets and player choices] -> (prepare, select, confirm using the selected slot) -> [BattleIntent for that opportunity]
## @GenUnit: Return: Pending preview and confirmed intent | SafeOverflow: Keep an unconfirmed action when no target is selected
## @Invariant: Authority: Pending selection and encounter-local target memory | LegalPath: Submit a confirmed choice through the room | Never: Write the combat table

var actor := ""
var slot := ""
var skill_id := ""
var candidates: Array[String] = []
var target := ""
var source := ""
var side := ""
var _memory: Dictionary[String, Dictionary] = {}


func prepare(caster: String, action_slot: String, selected_skill_id: String, target_mode: BattleSkill.Target,
		ordered_targets: Array, leftmost_ally: String) -> void:
	clear_pending()
	actor = caster
	slot = action_slot
	skill_id = selected_skill_id
	candidates.assign(ordered_targets)
	match target_mode:
		BattleSkill.Target.SELF:
			target = candidates[0]
			source = "固定自身"
			return
		BattleSkill.Target.OPPONENT:
			side = "enemies"
		BattleSkill.Target.ALLY, BattleSkill.Target.OTHER_ALLY:
			side = "allies"
	var remembered: String = _memory.get(actor, {}).get(side, "")
	if remembered in candidates:
		target = remembered
		source = "沿用记忆"
	elif target_mode != BattleSkill.Target.OTHER_ALLY or leftmost_ally != actor:
		target = candidates[0]
		source = "默认左一"


func select(unit: String) -> void:
	if side.is_empty() or unit not in candidates or unit == target:
		return
	target = unit
	source = "手动改选"
	_remember()


func move(delta: int) -> void:
	if side.is_empty() or candidates.is_empty():
		return
	var current := candidates.find(target)
	var index := clampi(current + delta, 0, candidates.size() - 1) if current >= 0 else (0 if delta > 0 else candidates.size() - 1)
	select(candidates[index])


func confirm(opportunity: BattleWindow, legal_targets: Array) -> BattleIntent:
	if source.is_empty() or target not in legal_targets:
		return null
	if not side.is_empty():
		_remember()
	if slot == "ultimate":
		return BattleIntent.ultimate(opportunity, actor, skill_id, target)
	return BattleIntent.action(opportunity, actor, skill_id, target)


func clear_pending() -> void:
	actor = ""
	slot = ""
	skill_id = ""
	candidates.clear()
	target = ""
	source = ""
	side = ""


func _remember() -> void:
	if not _memory.has(actor):
		_memory[actor] = {}
	_memory[actor][side] = target
