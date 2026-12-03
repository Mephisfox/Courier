class_name BattleEncounterSetup
extends Resource
## @GenDomain: [10_Content][Combat][Definition][Rev: 2] Define encounter-specific initial state
## @GenChain: [Encounter] -> (read initial HP overrides) -> [Prepared snapshot]
## @GenUnit: Return: Opening overrides keyed by unit definition
## @Invariant: Authority: Authored encounter overrides | LegalPath: Apply HP to the initial allied seats | Never: Store live battle state

@export var hp_overrides: Dictionary[String, int] = {}
