class_name BattleEnemyPolicy
extends Resource
## @GenDomain: [10_Content][Combat][Definition][Rev: 3] Define an enemy's regular skill order and energy budget
## @GenChain: [Enemy combat loadout] -> (read skill slots and budget) -> [Enemy selection and Round budget]
## @GenUnit: Return: Authored enemy policy
## @Invariant: Authority: Authored enemy preferences | LegalPath: Reference from the actor's combat loadout | Never: Store live spending or remaining time on the resource

@export var skill_order: Array[String] = ["skill_1"]
@export_range(0, 100, 1, "or_greater") var regular_energy_budget := 0
