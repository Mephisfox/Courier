class_name OpStat_ModifyDamageTaken
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Contribution][Rev: 1] Read the configured contribution at damage_mitigation
## @GenChain: [Active Power and its matched Op] -> (return the declared operand) -> [Domain reduction]
## @GenUnit: Return: Source-specific contribution
## @Invariant: Authority: Value supplied by this verb | LegalPath: Evaluated at its declared opening | Never: Consume or write while collecting

static var spec_type: Script = OpModifyDamageTaken
const OPERAND_RANGES := {"percent": [0, 10000]}
const OPERAND_CHOICES := {"factor_group": ["legacy_unspecified", "received_damage"]}


static func order_error(a: OpModifyDamageTaken, b: OpModifyDamageTaken) -> String:
	if a.factor_group == "received_damage" and b.factor_group == "received_damage":
		return ""
	if a.percent in [0, 100] or b.percent in [0, 100] or a.percent == b.percent:
		return ""
	if a.percent % 100 == 0 and b.percent % 100 == 0:
		return ""
	return "承伤倍率的取整顺序待定，请把合算项显式归入 received_damage 乘区"


static func contribution(spec: BattleOperationSpec) -> Variant:
	return (spec as OpModifyDamageTaken).percent
