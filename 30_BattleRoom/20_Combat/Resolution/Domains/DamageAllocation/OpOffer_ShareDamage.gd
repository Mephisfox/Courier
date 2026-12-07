class_name OpOffer_ShareDamage
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Contribution][Rev: 1] Read the configured contribution at damage_allocation
## @GenChain: [Active Power and its matched Op] -> (return the declared operand) -> [Domain reduction]
## @GenUnit: Return: Source-specific contribution
## @Invariant: Authority: Value supplied by this verb | LegalPath: Evaluated at its declared opening | Never: Consume or write while collecting

static var spec_type: Script = OpShareDamage
const OPERAND_RANGES := {"percent": [1, 100]}


static func contribution(spec: BattleOperationSpec) -> Variant:
	return (spec as OpShareDamage).percent
