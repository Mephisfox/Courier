class_name PL_DuePower
extends RefCounted
## @GenDomain: [30_BattleRoom][Combat][Clock][Rev: 1] Identify one exact clock participant at capture time
## @GenChain: [Boundary capture] -> (bind holder, mount key and instance ID) -> [Clock tick]
## @GenUnit: Return: Captured mount identity
## @Invariant: Authority: Power clock membership | LegalPath: Recheck this identity on delivery | Never: Hold a mutable live Power

var holder: String
var key: String
var instance_id: String


func _init(holder_id: String, mount_key: String, identity: String) -> void:
	holder = holder_id
	key = mount_key
	instance_id = identity
