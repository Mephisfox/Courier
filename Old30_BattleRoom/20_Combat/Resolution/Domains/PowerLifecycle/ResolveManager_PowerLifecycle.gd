class_name ResolveManager_PowerLifecycle
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Composition][Rev: 1] Pass current immunity to the Power installation rule
## @GenChain: [Power application] -> (read opening then install) -> [PL_Application]
## @GenUnit: Return: Outcome and accepted attachment
## @Invariant: Authority: Order of application opening and mount | LegalPath: Forward the matching contributions to installation | Never: Read tags or choose ownership

static func apply(run: BattleCandidate, source: String, recipient: String, definition: BattlePowerDefinition,
		stage: String, temporary := false) -> PL_Application:
	var immunity := Hook_PowerImmunity.matching(run, recipient, definition)
	return Resolve_InstallPower.apply(run, source, recipient, definition, stage, temporary, immunity)
