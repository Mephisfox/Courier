class_name OpOffer_NullifyOp
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Contribution][Rev: 1] Read the configured contribution at energy_write
## @GenChain: [Active Power and its matched Op] -> (return the declared operand) -> [Domain reduction]
## @GenUnit: Return: Source-specific contribution
## @Invariant: Authority: Value supplied by this verb | LegalPath: Evaluated at its declared opening | Never: Consume or write while collecting

const OPENING := {"event": "energy_write", "target": "power.holder", "verb": "nullify_op", "combine": "veto",
	"spending": ["none"]}


static func valid(spec: BattleOperationSpec, _valid_value: Callable) -> bool:
	var configured := spec as OpNullifyOp
	return configured != null and configured.target_op == "change_energy"


static func contribution(spec: BattleOperationSpec) -> Variant:
	return (spec as OpNullifyOp).target_op


static func denies_energy(catalog: BattleCatalog, table: Dictionary, holder: String, action_powers: Dictionary = {}) -> bool:
	for offer in Ctx_ReadPowerContributions.for_holder(catalog, table, holder, OPENING.event, not action_powers.is_empty(), action_powers):
		if offer.value == "change_energy":
			return true
	return false
