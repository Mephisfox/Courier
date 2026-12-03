class_name BattleStatus
extends Control
## @GenDomain: [30_BattleRoom][Combat][View][Rev: 3] Present the shared battle status
## @GenChain: [Playback frame and presented affordances] -> (format round, phase, reserve and feedback) -> [Scene labels]
## @GenUnit: Return: Battle status text
## @Invariant: Authority: Status wording | LegalPath: Read the supplied presentation frame | Never: Advance the round or modify units


func present(frame: Dictionary, active_actor: String, hint: String, caption: String = "") -> void:
	%Hint.text = hint
	%FrameStatus.visible = not frame.is_empty()
	if frame.is_empty():
		return
	%Round.text = "第 %d 轮" % frame["round"]
	%Phase.text = _phase_text(frame, active_actor)
	%Caption.text = caption
	var reserve: String = frame["reserve"]
	%Reserve.text = "待机  %s" % (frame["units"][reserve]["name"] if not reserve.is_empty() else "已入场")


func _phase_text(frame: Dictionary, actor: String) -> String:
	if frame["phase"] == "finished":
		return "战斗胜利" if frame["winner"] == "ally" else "战斗失败"
	match frame["phase"]:
		"player":
			var unit: Dictionary = frame["units"].get(actor, {})
			return "我方回合" if unit.is_empty() else "我方回合 · " + String(unit["name"])
		"enemy":
			return "敌方回合"
	return "战斗准备"
