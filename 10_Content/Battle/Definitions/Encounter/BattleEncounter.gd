class_name BattleEncounter
extends Resource
## @GenDomain: [10_Content][Combat][Definition][Rev: 6] Describe enemy formation, order, seed and initial state overrides
## @GenChain: [Authored encounter and enemy characters] -> (read seats, action order, seed and optional setup) -> [Encounter preparation and battle progression]
## @GenUnit: Return: Encounter configuration and initial state overrides
## @Invariant: Authority: Authored encounter data | LegalPath: Reference the enemies and initial setup within this encounter | Never: Store actor policy or live combat state

@export var id := ""
@export var display_name := ""
@export var enemy_seats: Array[CharacterDefinition] = []
@export var enemy_order: Array[String] = []
@export var seed_value := 1239
@export var setup: BattleEncounterSetup
