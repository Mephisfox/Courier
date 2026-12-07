extends Control
## @GenDomain: [20_World][Party][View][Rev: 6] Edit and save formation and gear together
## @GenChain: [Saved character paths and picker selections] -> (load character resources and edit a local draft) -> [Formation paths committed through Profile]
## @GenUnit: Return: Editable formation and save feedback | SafeOverflow: Retain the draft on save failure
## @Invariant: Authority: Unsaved formation draft | LegalPath: Submit the updated formation through Profile | Never: Change ownership or save directly from the page

@export_file("*.tscn") var lobby_scene: String

var _draft: Array[CharacterDefinition] = []
var _selected_slot := 0
@onready var _slots: Array[Button] = [%Slot1, %Slot2, %Slot3, %Slot4, %Slot5]


func _ready() -> void:
	var profile: Dictionary = Profile.snapshot()
	%CharacterEquipment.setup(profile)
	var read_character := func(path: String) -> CharacterDefinition:
		return load(path) as CharacterDefinition if not path.is_empty() else null
	_draft.assign(profile["party"].map(read_character))
	var owned: Array[CharacterDefinition] = []
	owned.assign(profile["owned"].map(read_character))
	%CharacterPicker.set_characters(owned)
	for index in _slots.size():
		var slot_button := _slots[index]
		slot_button.tooltip_text = "点击选择角色，拖到另一站位可交换"
		slot_button.set_drag_forwarding(
			_get_slot_drag_data.bind(index),
			_can_drop_slot_data.bind(index),
			_drop_slot_data.bind(index),
		)
	_refresh_slots()


func _select_slot(slot: int) -> void:
	_selected_slot = slot
	%CharacterPicker.open_for_slot(slot + 1)


func _get_slot_drag_data(_at_position: Vector2, slot: int) -> Button:
	var preview := Button.new()
	var character := _draft[slot]
	preview.text = character.display_name if character != null else "空位"
	preview.custom_minimum_size = Vector2(240, 80)
	preview.add_theme_font_size_override("font_size", 32)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_drag_preview(preview)
	return _slots[slot]


func _can_drop_slot_data(_at_position: Vector2, data: Variant, slot: int) -> bool:
	return data is Button and data != _slots[slot] and _slots.has(data)


func _drop_slot_data(_at_position: Vector2, source: Button, slot: int) -> void:
	_assign_to_slot(slot, _draft[_slots.find(source)])


func _assign(character: CharacterDefinition) -> void:
	_assign_to_slot(_selected_slot, character)


func _assign_to_slot(slot: int, character: CharacterDefinition) -> void:
	var previous_slot := _draft.find(character)
	if previous_slot == slot:
		return
	if previous_slot >= 0:
		_draft[previous_slot] = _draft[slot]
	_draft[slot] = character
	_draft_changed()
	_refresh_slots()


func _draft_changed() -> void:
	var saved: Dictionary = Profile.snapshot()
	var changed: bool = _draft_paths() != saved.party or %CharacterEquipment.inventory != saved.get("gear", {})
	%PartyStatus.text = "有未保存的改动" if changed else ""


func _save() -> void:
	var candidate: Dictionary = Profile.snapshot()
	candidate["party"] = _draft_paths()
	candidate["gear"] = %CharacterEquipment.inventory
	var error: String = Profile.commit(candidate)
	%PartyStatus.text = "编队与装备已保存" if error.is_empty() else error


func _refresh_slots() -> void:
	for index in _slots.size():
		var role := "待机" if index == 4 else "首发"
		var character := _draft[index]
		_slots[index].text = "%d 号位 · %s\n%s" % [index + 1, role, character.display_name if character != null else "空位"]


func _draft_paths() -> Array:
	return _draft.map(func(character: CharacterDefinition): return character.resource_path if character != null else "")


func _back_to_lobby() -> void:
	var error := get_tree().change_scene_to_file(lobby_scene)
	if error != OK:
		%PartyStatus.text = "无法返回大厅（%s）。" % error_string(error)
