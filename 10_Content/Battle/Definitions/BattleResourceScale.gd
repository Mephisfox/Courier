class_name BattleResourceScale
extends RefCounted
## @GenDomain: [10_Content][Combat][Definition][Rev: 1] Define the battle's charge capacity and default energy scale
## @GenChain: [Shared resource scale] -> (supply numeric limits and defaults) -> [Content validation, unit initialization and resource writes]
## @GenUnit: Return: Maximum charge, default energy capacity and recovery unit
## @Invariant: Authority: Shared resource scale | LegalPath: Read constants from Content or runtime | Never: Depend on a rule or a live unit

const MAX_CHARGE := 100
const DEFAULT_MAX_ENERGY := 40
const DEFAULT_ENERGY_UNIT := 10
