class_name GearInventory
extends RefCounted
## @GenDomain: [20_World][Gear][Rule][Rev: 1] Resolve independently owned pieces and their wearers
## @GenChain: [Saved instance records] -> (validate ownership and collect equipped gear in slot order) -> [Party draft and battle snapshot]
## @GenUnit: Return: Ordered gear definitions or an invalid inventory diagnostic
## @Invariant: Authority: One wearer per piece and one piece per wearer slot | LegalPath: Edit the draft before Profile commits it | Never: Write to gear definitions

static func starting(definitions: Array[GearDefinition]) -> Dictionary:
	var inventory := {}
	for definition in definitions:
		var instance_id := str(inventory.size() + 1)
		inventory[instance_id] = {"definition": definition.resource_path if definition != null else "", "wearer": ""}
	return inventory


static func valid(inventory: Variant, owned: Array) -> bool:
	if not inventory is Dictionary:
		return false
	var used := {}
	for instance_id: Variant in inventory:
		var item: Variant = inventory[instance_id]
		if not instance_id is String or instance_id.is_empty() or not item is Dictionary:
			return false
		var path: Variant = item.get("definition")
		if not path is String or not path.begins_with("res://10_Content/Gear/") or path != path.simplify_path() \
				or not path.ends_with(".tres") or not ResourceLoader.exists(path):
			return false
		var gear := load(path) as GearDefinition
		var wearer: Variant = item.get("wearer")
		if gear == null or not gear.is_valid() or not wearer is String:
			return false
		if wearer.is_empty():
			continue
		if not owned.has(wearer):
			return false
		var slots: Array = used.get(wearer, [])
		if slots.has(gear.slot):
			return false
		slots.append(gear.slot)
		used[wearer] = slots
	return true


static func worn(inventory: Dictionary, wearer: String) -> Array[GearDefinition]:
	var by_slot := {}
	for item: Dictionary in inventory.values():
		if item.wearer == wearer:
			var gear := load(item.definition) as GearDefinition
			by_slot[gear.slot] = gear
	var ordered: Array[GearDefinition] = []
	for slot: int in GearDefinition.Slot.values():
		if by_slot.has(slot):
			ordered.append(by_slot[slot])
	return ordered


static func change(inventory: Dictionary, wearer: String, slot: int, instance_id: String) -> bool:
	if wearer.is_empty() or not slot in GearDefinition.Slot.values():
		return false
	if not instance_id.is_empty():
		var item: Dictionary = inventory.get(instance_id, {})
		if item.is_empty() or item.wearer not in ["", wearer]:
			return false
		var gear := load(item.definition) as GearDefinition
		if gear.slot != slot:
			return false
	for item: Dictionary in inventory.values():
		if item.wearer == wearer and (load(item.definition) as GearDefinition).slot == slot:
			item.wearer = ""
	if not instance_id.is_empty():
		inventory[instance_id].wearer = wearer
	return true
