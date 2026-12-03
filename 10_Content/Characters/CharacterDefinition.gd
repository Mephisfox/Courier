class_name CharacterDefinition
extends Resource
## @GenDomain: [10_Content][Characters][Definition][Rev: 2] Define one named character or enemy
## @GenChain: [Character resource] -> (expose identity and a combat file path) -> [World display and battle input]
## @GenUnit: Return: Character identity and combat resource address
## @Invariant: Authority: Identity and display name | LegalPath: Serialize the combat address as a path | Never: Load or hold the battle resource here

@export var id := ""
@export var display_name := ""
@export_file("*.tres") var combat_path: String
