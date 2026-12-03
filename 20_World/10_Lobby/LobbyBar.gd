extends Control
## @GenDomain: [20_World][Navigation][View][Rev: 1] LobbyBar animates a lobby strip on mouse hover
## @GenChain: [Mouse enter or exit] -> (tween the strip surface) -> [Color and edge feedback]
## @GenUnit: Return: Hover feedback | SafeOverflow: Retarget an in-progress animation
## @Invariant: Authority: Own strip appearance | LegalPath: Animate the Surface child and its local style | Never: Resize the hover area

@export var expands_up := false
@export var hover_color := Color(0.16, 0.22, 0.31)

var _surface: Control
var _style: StyleBoxFlat
var _rest_color: Color
var _hover_tween: Tween


func _ready() -> void:
	_surface = $Surface
	_style = _surface.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	_surface.add_theme_stylebox_override("panel", _style)
	_rest_color = _style.bg_color


func _set_hovered(hovered: bool) -> void:
	if _hover_tween:
		_hover_tween.kill()
	var edge := "offset_top" if expands_up else "offset_bottom"
	var expanded_offset := -16.0 if expands_up else 16.0
	_hover_tween = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_hover_tween.tween_property(_style, "bg_color", hover_color if hovered else _rest_color, 0.16)
	_hover_tween.tween_property(_surface, edge, expanded_offset if hovered else 0.0, 0.16)
