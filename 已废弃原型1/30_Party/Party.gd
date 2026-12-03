extends Control
## @GenDomain: [30_Party][Roster][View][Rev: 1] Party edits five formation slots
## @GenChain: [Saved party and selection] -> (edit formation draft) -> [GameRoot save or start request]
## @GenUnit: Return: Formation draft and save feedback | SafeOverflow: Preserve the editable draft
## @Invariant: Authority: Unsaved formation draft | LegalPath: Submit all five slots to GameRoot | Never: Start the table from unsaved slots

const RosterButton := preload("res://30_Party/RosterButton.tscn")
const Roster := preload("res://100_Content/roster.gd")

var game: Node
var draft: Array = []
var owned: Array = []
var selected_slot := 0
var choices: Array[Button] = []
@onready var slots: Array[Button] = [%Slot1, %Slot2, %Slot3, %Slot4, %Slot5]
@onready var roster: GridContainer = %OwnedRoster
@onready var status: Label = %PartyStatus
@onready var save: Button = %Save
@onready var start: Button = %Start
@onready var back: Button = %Back


func setup(root: Node) -> void:
	game = root


func _ready() -> void:
	var profile: Dictionary = game.profile()
	draft = profile["party"].duplicate()
	owned = profile["owned"].duplicate()
	for id: String in owned:
		var button := RosterButton.instantiate() as Button
		button.name = "Pick_" + id
		button.text = Roster.character_name(id)
		button.pressed.connect(_assign.bind(id))
		roster.add_child(button)
		choices.append(button)
	_refresh(false)


func _back_to_lobby() -> void:
	game.go("lobby")


func _select_slot(index: int) -> void:
	selected_slot = index
	_refresh(false)


func _assign(id: String) -> void:
	var previous := draft.find(id)
	if previous >= 0:
		draft[previous] = draft[selected_slot]
	draft[selected_slot] = id
	status.text = "编队待保存"
	_refresh(false)


func _save() -> void:
	_refresh(true)
	var error: String = await game.save_party(draft)
	status.text = "编队已保存" if error.is_empty() else error
	_refresh(false)


func _start() -> void:
	await game.go("battle", draft, "regular")


func _refresh(busy: bool) -> void:
	for index in range(slots.size()):
		var prefix := "待机" if index == 4 else str(index + 1)
		slots[index].text = "%s\n%s" % [prefix, Roster.character_name(draft[index])]
		slots[index].set_pressed_no_signal(index == selected_slot)
		slots[index].disabled = busy
	for button in choices:
		button.disabled = busy
	save.disabled = busy
	start.disabled = busy
	back.disabled = busy
