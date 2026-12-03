class_name NewGameDefaults
extends Resource
## @GenDomain: [10_Content][Profile][Definition][Rev: 2] Define the starting ownership, formation and currency for a new game
## @GenChain: [Authored starter characters and balance] -> (read their resource paths) -> [Profile initialization]
## @GenUnit: Return: Initial owned characters, formation and currency
## @Invariant: Authority: Authored new-game defaults | LegalPath: Read when initializing a new profile | Never: Edit a loaded profile

@export var owned: Array[CharacterDefinition] = []
@export var party: Array[CharacterDefinition] = []
@export_range(0, 99999) var currency := 0
