class_name OpOffer_ShareDamage
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Contribution][Rev: 1] Read the configured contribution at damage_allocation
## @GenChain: [Active Power and its matched Op] -> (return the declared operand) -> [Domain reduction]
## @GenUnit: Return: Source-specific contribution
## @Invariant: Authority: Value supplied by this verb | LegalPath: Evaluated at its declared opening | Never: Consume or write while collecting

const OPENING := {"event": "damage_allocation", "target": "power.source", "verb": "share_damage", "combine": "share",
	"spending": ["none", "adopted"]}


static func valid(spec: BattleOperationSpec, _valid_value: Callable) -> bool:
	var configured := spec as OpShareDamage
	return configured != null and configured.percent > 0 and configured.percent <= 100


static func contribution(spec: BattleOperationSpec) -> Variant:
	return (spec as OpShareDamage).percent
