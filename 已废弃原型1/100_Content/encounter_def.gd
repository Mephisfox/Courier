extends Resource
## @GenDomain: [100_Content][Combat][Definition][Rev: 1] EncounterDef describes enemy formation and opening conditions
## @GenChain: [Authored encounter] -> (read seats, action order and timer) -> [Initial table and enemy policy]
## @GenUnit: Return: Encounter parameters and optional scripted opener
## @Invariant: Authority: Encounter setup data | LegalPath: Resolve unit and skill IDs through the catalog | Never: Store current enemy progress here

@export var id := ""
@export var enemy_seats: Array[String] = []
@export var enemy_order: Array[String] = []
@export var timer_unit := ""
@export var timer_turns := 0
@export var opening_guard_hp := 0
@export var opening_focus_unit := ""
@export var opening_skill := ""
@export var seed_value := 1239
