class_name BattleEnergyBar
extends HBoxContainer
## @GenDomain: [30_BattleRoom][Combat][View][Rev: 2] Display the unit's configured energy cells
## @GenChain: [Presented energy, maximum and unit] -> (size and fill cells in order) -> [ProgressBar values]
## @GenUnit: Return: Segmented energy display
## @Invariant: Authority: Energy meter appearance | LegalPath: Read the presented energy | Never: Change a unit's energy


func present(energy: int, maximum: int, unit: int) -> void:
	var count := ceili(float(maximum) / unit)
	while get_child_count() > count:
		var extra := get_child(get_child_count() - 1)
		remove_child(extra)
		extra.queue_free()
	while get_child_count() < count:
		var cell := ProgressBar.new()
		cell.name = "Segment%d" % (get_child_count() + 1)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_vertical = Control.SIZE_FILL
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.show_percentage = false
		add_child(cell)
	for index in count:
		var cell := get_child(index) as ProgressBar
		var capacity := mini(unit, maximum - index * unit)
		cell.max_value = capacity
		cell.size_flags_stretch_ratio = float(capacity) / unit
		cell.set_value_no_signal(energy)
		energy -= capacity
