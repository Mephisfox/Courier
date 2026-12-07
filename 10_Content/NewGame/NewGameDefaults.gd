class_name NewGameDefaults
extends Resource
## @GenDomain: [10_Content][Profile][Definition][Rev: 3] Define starting characters, formation, gear copies and currency
## @GenChain: [Authored starter characters and balance] -> (read their resource paths) -> [Profile initialization]
## @GenUnit: Return: Initial owned characters, formation and currency
## @Invariant: Authority: Authored new-game defaults | LegalPath: Read when initializing a new profile | Never: Edit a loaded profile

@export var owned: Array[CharacterDefinition] = []
@export var party: Array[CharacterDefinition] = []
@export var gear: Array[GearDefinition] = []
@export_range(0, 99999) var currency := 0
