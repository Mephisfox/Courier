class_name BattleLoadout
extends Resource
## @GenDomain: [10_Content][Characters][Definition][Rev: 7] Define the authored combat loadout shared by player characters and enemies
## @GenChain: [Character's combat resource] -> (read base stats, energy scale, equipped skill references, starting Powers and enemy policy) -> [BattleCatalog setup]
## @GenUnit: Return: Base stats, energy configuration, equipped skills, starting Powers and optional enemy policy
## @Invariant: Authority: Authored combat loadout | LegalPath: Link skill and starting Power resources in the Inspector | Never: Store identity or live unit state

@export var hp := 1
@export var base_attack := 0
@export var base_defense := 0
@export var max_energy := BattleResourceScale.DEFAULT_MAX_ENERGY
@export var energy_unit := BattleResourceScale.DEFAULT_ENERGY_UNIT
@export var skills: Array[BattleSkill] = []
@export var starting_powers: Array[BattlePowerDefinition] = []
@export var enemy_policy: BattleEnemyPolicy
