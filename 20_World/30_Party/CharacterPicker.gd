extends PopupPanel
## @GenDomain: [20_World][Party][View][Rev: 3] CharacterPicker presents character resources in a modal window
## @GenChain: [Selected slot and owned character resources] -> (display selectable characters) -> [Selected character resource]
## @GenUnit: Return: Character choice | SafeOverflow: Close without emitting a choice
## @Invariant: Authority: Character choice UI | LegalPath: Emit character_selected on selection | Never: Edit or save the formation

signal character_selected(character: CharacterDefinition)


func set_characters(characters: Array[CharacterDefinition]) -> void:
	for character in characters:
		if character == null:
			continue
		var button := Button.new()
		button.name = "Pick_" + character.resource_path.get_base_dir().get_file()
		button.text = character.display_name
		button.custom_minimum_size.y = 84.0
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_choose.bind(character))
		%OwnedRoster.add_child(button)


func open_for_slot(slot_number: int) -> void:
	%Title.text = "为 %d 号位选择角色" % slot_number
	popup_centered(min_size)


func _choose(character: CharacterDefinition) -> void:
	hide()
	character_selected.emit(character)
