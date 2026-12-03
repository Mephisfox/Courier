class_name BattleEventReaction
extends Resource
## @GenDomain: [10_Content][Combat][Definition][Rev: 6] Define one event response owned by a Power
## @GenChain: [Power definition] -> (read local ID, event, trigger identity, conditions and ordered operations) -> [Validated reaction]
## @GenUnit: Return: Shared response definition consumed by the interpreter
## @Invariant: Authority: Authored response inside one Power | LegalPath: Keep runtime trigger identities on the owning Power instance | Never: Store instance mutations here

@export var id := ""
@export var display_name := ""
@export var event := ""
@export_enum("field", "field_and_reserve", "target", "source", "expired_instance") var scope := "field"
@export var priority := 0
@export_enum("none", "cycle", "round", "turn", "action", "damage") var once_per := "none"
@export var conditions: Array[Dictionary] = []
@export var operations: Array[BattleOperationSpec] = []
