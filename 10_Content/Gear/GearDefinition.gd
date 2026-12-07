class_name GearDefinition
extends Resource
## @GenDomain: [10_Content][Gear][Definition][Rev: 1] Define one equippable kind of gear
## @GenChain: [Inspector] -> (describe slot, fixed attributes and opening grants) -> [Character preview and preparation]
## @GenUnit: Return: Shared gear definition for independently owned copies
## @Invariant: Authority: Authored gear values | LegalPath: Refer to powers by Resource | Never: Store a wearer's identity here

enum Slot { HEAD, HANDS, FEET, CHEST, ACCESSORY }
const SLOT_NAMES := ["头", "手", "脚", "胸", "饰品"]

@export_group("Identity")
@export var id := ""
@export var display_name := ""
@export var slot: Slot = Slot.HEAD
@export_group("Stats")
@export var stats := StatBlock.new()
@export_group("Starting Powers")
@export var starting_powers: Array[BattlePowerDefinition] = []


func is_valid() -> bool:
	return not id.is_empty() and not display_name.is_empty() and slot in Slot.values() \
		and stats != null and not starting_powers.has(null)
