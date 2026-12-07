class_name OpStat_ModifyHealingReceived
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Contribution][Rev: 1] Read the configured contribution at healing_received
## @GenChain: [Active Power and its matched Op] -> (return the declared operand) -> [Domain reduction]
## @GenUnit: Return: Source-specific contribution
## @Invariant: Authority: Value supplied by this verb | LegalPath: Evaluated at its declared opening | Never: Consume or write while collecting

static var spec_type: Script = OpModifyHealingReceived
const OPERAND_RANGES := {"percent": [0, 10000]}


static func contribution(spec: BattleOperationSpec) -> Variant:
	return (spec as OpModifyHealingReceived).percent
