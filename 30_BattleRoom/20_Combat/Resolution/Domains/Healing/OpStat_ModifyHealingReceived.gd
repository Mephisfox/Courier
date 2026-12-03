class_name OpStat_ModifyHealingReceived
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Contribution][Rev: 1] Read the configured contribution at healing_received
## @GenChain: [Active Power and its matched Op] -> (return the declared operand) -> [Domain reduction]
## @GenUnit: Return: Source-specific contribution
## @Invariant: Authority: Value supplied by this verb | LegalPath: Evaluated at its declared opening | Never: Consume or write while collecting

const OPENING := {"event": "healing_received", "target": "power.holder", "verb": "modify_healing_received", "combine": "factor",
	"spending": ["none"]}


static func valid(spec: BattleOperationSpec, _valid_value: Callable) -> bool:
	var configured := spec as OpModifyHealingReceived
	return configured != null and configured.percent >= 0 and configured.percent <= 10000


static func contribution(spec: BattleOperationSpec) -> Variant:
	return (spec as OpModifyHealingReceived).percent
