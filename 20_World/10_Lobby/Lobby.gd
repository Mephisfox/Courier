extends Control
## @GenDomain: [20_World][Navigation][View][Rev: 2] Lobby displays currency and opens the noncombat pages
## @GenChain: [Profile snapshot and page destinations] -> (render currency and handle navigation) -> [Lobby balance and selected page]
## @GenUnit: Return: Currency display and player navigation | SafeOverflow: Keep the lobby open and show the scene error
## @Invariant: Authority: Lobby controls and their destinations | LegalPath: Read Profile data and navigate through SceneTree | Never: Write the player profile from the lobby

@export_file("*.tscn") var gacha_scene: String
@export_file("*.tscn") var party_scene: String
@export_file("*.tscn") var map_scene: String


func _ready() -> void:
	var profile: Dictionary = Profile.snapshot()
	%Balance.text = "抽卡币 %d" % profile["currency"]
	%LobbyStatus.text = Profile.load_notice


func _open_gacha() -> void:
	_open_page(gacha_scene)


func _open_party() -> void:
	_open_page(party_scene)


func _open_map() -> void:
	_open_page(map_scene)


func _open_page(scene_path: String) -> void:
	var error := get_tree().change_scene_to_file(scene_path)
	if error != OK:
		%LobbyStatus.text = "无法打开页面（%s）。" % error_string(error)
