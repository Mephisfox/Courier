class_name BattleResourceScale
extends RefCounted
## @GenDomain: [10_Content][Combat][Definition][Rev: 2] Define default energy scale
## @GenChain: [Shared resource scale] -> (supply numeric limits and defaults) -> [Content validation, unit initialization and resource writes]
## @GenUnit: Return: Default energy capacity and recovery unit
## @Invariant: Authority: Shared resource scale | LegalPath: Read constants from Content or runtime | Never: Depend on a rule or a live unit

const DEFAULT_MAX_ENERGY := 40
const DEFAULT_ENERGY_UNIT := 10
