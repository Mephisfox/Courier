class_name OpStat_ModifyDefense
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Contribution][Rev: 1] Read the configured contribution at read_defense
## @GenChain: [Active Power and its matched Op] -> (return the declared operand) -> [Domain reduction]
## @GenUnit: Return: Source-specific contribution
## @Invariant: Authority: Value supplied by this verb | LegalPath: Evaluated at its declared opening | Never: Consume or write while collecting

const OPENING := {"event": "read_defense", "target": "power.holder", "verb": "modify_defense", "combine": "state",
	"spending": ["none", "damage_adopted", "action_adopted"]}


static func valid(spec: BattleOperationSpec, _valid_value: Callable) -> bool:
	var configured := spec as OpModifyDefense
	return configured != null


static func contribution(spec: BattleOperationSpec) -> Variant:
	return (spec as OpModifyDefense).bonus
