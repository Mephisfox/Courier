class_name CharacterEquipment
extends PanelContainer
## @GenDomain: [20_World][Gear][View][Rev: 1] Show each owned character's stat sources and five gear slots
## @GenChain: [Profile inventory] -> (select wearer, preview draft and publish edits) -> [Party save]
## @GenUnit: Return: Unsaved inventory with stable individual piece IDs
## @Invariant: Authority: Local equipment draft | LegalPath: Commit through Party and Profile | Never: Equip gear by party position

signal edited

var inventory: Dictionary
var _wearer := ""
var _choices: Array[OptionButton] = []
var _numbers: Array[Label] = []


func setup(profile: Dictionary) -> void:
	inventory = profile.get("gear", {}).duplicate(true)
	for path: String in profile.owned:
		var character := load(path) as CharacterDefinition
		%Wearer.add_item(character.display_name)
		%Wearer.set_item_metadata(%Wearer.item_count - 1, path)
	for header in ["属性", "自身", "装备", "合计"]:
		_add_cell(header)
	for stat in ["生命上限", "攻击", "防御"]:
		_add_cell(stat)
		for column in 3:
			_numbers.append(_add_cell(""))
	for slot: int in GearDefinition.Slot.values():
		var label := Label.new()
		label.text = GearDefinition.SLOT_NAMES[slot]
		%Slots.add_child(label)
		var choice := OptionButton.new()
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.clip_text = true
		choice.item_selected.connect(_select_item.bind(slot))
		%Slots.add_child(choice)
		_choices.append(choice)
	_select_wearer(0)


func _select_wearer(index: int) -> void:
	_wearer = %Wearer.get_item_metadata(index)
	_refresh()


func _select_item(index: int, slot: int) -> void:
	var instance_id: String = _choices[slot].get_item_metadata(index)
	if GearInventory.change(inventory, _wearer, slot, instance_id):
		edited.emit()
	_refresh()


func _refresh() -> void:
	var character := load(_wearer) as CharacterDefinition
	var loadout := load(character.combat_path) as BattleLoadout
	var equipped := GearInventory.worn(inventory, _wearer)
	var panel := loadout.panel(equipped)
	var index := 0
	for stat in ["max_hp", "attack", "defense"]:
		for source in ["own", "gear", "total"]:
			_numbers[index].text = str(panel[source].get(stat))
			index += 1
	for choice in _choices:
		choice.clear()
		choice.add_item("空")
		choice.set_item_metadata(0, "")
	for instance_id: String in inventory:
		var item: Dictionary = inventory[instance_id]
		if item.wearer not in ["", _wearer]:
			continue
		var piece := load(item.definition) as GearDefinition
		var choice := _choices[piece.slot]
		choice.add_item("%s #%s" % [piece.display_name, instance_id])
		var option := choice.item_count - 1
		choice.set_item_metadata(option, instance_id)
		if item.wearer == _wearer:
			choice.select(option)
	var powers := PackedStringArray()
	for piece in equipped:
		for power in piece.starting_powers:
			powers.append(power.display_name)
	%Grants.text = "装备授予：" + "、".join(powers)
	%Grants.visible = not powers.is_empty()


func _add_cell(value: String) -> Label:
	var label := Label.new()
	label.text = value
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	%StatValues.add_child(label)
	return label
