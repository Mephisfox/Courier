extends Control
## @GenDomain: [20_World][Navigation][View][Rev: 5] Map shows level progress and opens the selected room
## @GenChain: [Selected encounter path and saved World snapshot] -> (request room preparation and change scene) -> [Battle room]
## @GenUnit: Return: Navigation to the selected room or lobby | SafeOverflow: Show the entry error and keep the map open
## @Invariant: Authority: Map controls and navigation | LegalPath: Change scenes through SceneTree | Never: Modify the player profile

@export_file("*.tscn") var lobby_scene: String
@export_file("*.tscn") var battle_scene: String


func _ready() -> void:
	var location: BattleLocation = %TestBattle
	%Availability.text = "已通关" if Profile.location_cleared(location.location_id) else "未通关"


func _enter_test_battle() -> void:
	if not Profile.content_error.is_empty():
		%MapStatus.text = Profile.content_error
		return
	var location: BattleLocation = %TestBattle
	if battle_scene.is_empty() or location.encounter_path.is_empty() or location.location_id.is_empty():
		%MapStatus.text = "战斗入口配置不完整。"
		return
	var prepared := BattlePrepareRoom.prepare(location.location_id, location.encounter_path, Profile.battle_snapshot())
	var entry_error: String = prepared["error"]
	if not entry_error.is_empty():
		%MapStatus.text = entry_error
		return
	var room_scene := load(battle_scene) as PackedScene
	if room_scene == null:
		%MapStatus.text = "找不到战斗场景：%s" % battle_scene
		return
	var instance := room_scene.instantiate()
	var room := instance as BattleRoom
	if room == null:
		if instance != null:
			instance.free()
		%MapStatus.text = "战斗场景的根节点缺少房间脚本。"
		return
	entry_error = room.prepare_entry(prepared["entry"], Profile.commit_battle_result, scene_file_path)
	if not entry_error.is_empty():
		room.free()
		%MapStatus.text = entry_error
		return
	var error := get_tree().change_scene_to_node(room)
	if error != OK:
		room.free()
		%MapStatus.text = "无法进入战斗（%s）。" % error_string(error)


func _back_to_lobby() -> void:
	var error := get_tree().change_scene_to_file(lobby_scene)
	if error != OK:
		%MapStatus.text = "无法返回大厅（%s）。" % error_string(error)
