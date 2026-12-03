class_name Hook_PowerImmunity
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Hook][Rev: 1] Read matching immunities before applying a definition
## @GenChain: [Holder and incoming Power tags] -> (read applicable immunity sources) -> [Power installation]
## @GenUnit: Return: Matching contributions with instance identity
## @Invariant: Authority: Power immunity opening | LegalPath: Match tags on this specific application | Never: Spend immunity or change a mount

const IMMUNITY_TAGS := "power_immunity_tags"
const CONTRIBUTIONS := {IMMUNITY_TAGS: {"type": TYPE_PACKED_STRING_ARRAY}}


static func matching(run: BattleCandidate, recipient: String, definition: BattlePowerDefinition) -> Array[Dictionary]:
	var matches: Array[Dictionary] = []
	if definition.tags.is_empty():
		return matches
	for contribution in Ctx_ReadPowerContributions.at_opening(run, recipient, run.current_action_id(), IMMUNITY_TAGS):
		for tag: String in contribution.value:
			if definition.tags.has(tag):
				matches.append(contribution)
				break
	return matches
