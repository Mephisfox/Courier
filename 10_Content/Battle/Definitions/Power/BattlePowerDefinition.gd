class_name BattlePowerDefinition
extends Resource
## @GenDomain: [10_Content][Combat][Definition][Rev: 7] Define a Power's attachment, lifetime, contributions and event reactions
## @GenChain: [Referenced Power resource] -> (supply merge rules, instance defaults and effects) -> [Attachment, resolution and lifetime clocks]
## @GenUnit: Return: Shared power definition
## @Invariant: Authority: Authored power defaults | LegalPath: Load through BattleCatalog | Never: Store runtime counters here

@export var id := ""
@export var display_name := ""
@export_enum("unit", "action") var ownership := "unit"
@export var per_source := false
@export var stack_layers := false
@export var initial_count := 0
@export var max_count := 0
@export_enum("battle", "cycle", "round", "turn_finish", "turn_prepare", "round_prepare") var duration_clock := "battle"
@export var duration := 0
@export_enum("none", "action", "damage") var use_scope := "none"
@export var uses := 0
@export var max_layers := 1
@export_enum("none", "guard") var presentation := "none"
@export var tags := PackedStringArray()
@export var values: Dictionary = {}
@export var reactions: Array[BattleEventReaction] = []
