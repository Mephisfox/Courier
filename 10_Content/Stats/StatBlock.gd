@tool
class_name StatBlock
extends Resource
## @GenDomain: [10_Content][Stats][Definition][Rev: 1] Define the three additive character and gear attributes
## @GenChain: [Character or gear resource] -> (add fixed integer attributes) -> [Detached loadout totals]
## @GenUnit: Return: Max HP, attack and defense
## @Invariant: Authority: Fixed stat arithmetic | LegalPath: Sum into a fresh block | Never: Mutate an authored resource when previewing gear

@export var max_hp := 0
@export var attack := 0
@export var defense := 0


func plus(other: StatBlock) -> StatBlock:
	var result := StatBlock.new()
	result.max_hp = max_hp + other.max_hp
	result.attack = attack + other.attack
	result.defense = defense + other.defense
	return result
