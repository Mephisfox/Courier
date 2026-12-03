class_name BattleUnitView
extends Button
## @GenDomain: [30_BattleRoom][Combat][View][Rev: 5] Present the occupant of one battlefield position
## @GenChain: [Playback unit, targeting preview and optional committed enemy budget] -> (update scene controls and meters) -> [Unit body, status and native button]
## @GenUnit: Return: Visible occupant, lethal hit flash, defeat marker and button affordance
## @Invariant: Authority: Appearance of one battlefield position | LegalPath: Render the supplied playback frame | Never: Change combat state or decide legal targets

@export var meters: BattleEnemyMeters


func present(unit: Dictionary, flashing: bool, targeted: bool, acting: bool,
		can_click: bool, next_budget: int = -1) -> void:
	var defeated: bool = unit["hp"] == 0
	var show_defeated := defeated and not flashing
	disabled = not can_click
	tooltip_text = unit["name"]
	%UnitName.text = "阵亡" if show_defeated else unit["name"]
	%Defeated.visible = show_defeated
	%Flash.visible = flashing
	%TargetOutline.visible = not defeated and not flashing and targeted
	%ActorOutline.visible = not defeated and not flashing and not targeted and acting
	%GuardStatus.visible = not defeated and unit["powers"].values().any(func(power): return power["presentation"] == "guard")
	if meters != null:
		meters.present(unit, next_budget)
