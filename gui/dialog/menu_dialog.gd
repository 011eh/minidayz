extends Dialog

var body: VBoxContainer
var cancel_button: Button
var _title_source := ""
var _accept_source := ""

func _ready() -> void:
	background = %Background
	background.size = Vector2(318, 224)
	body = VBoxContainer.new()
	body.name = &"Body"
	body.theme_type_variation = &"MenuFields"
	body.position = Vector2(16, 36)
	body.size = Vector2(286, 124)
	background.add_child(body)
	cancel_button = Button.new()
	cancel_button.name = &"Cancel"
	cancel_button.theme_type_variation = &"WoodButton"
	cancel_button.text = tr("Cancel")
	cancel_button.size = Vector2(160, 39)
	cancel_button.position = Vector2(79, 171)
	cancel_button.pressed.connect(cancel)
	background.add_child(cancel_button)
	cancel_button.hide()
	super._ready()

func configure(title: String, accept_text: String, with_cancel := false) -> void:
	_title_source = title
	_accept_source = accept_text
	%Title.text = tr(title)
	%ButtonLabel.text = tr(accept_text)
	cancel_button.visible = with_cancel
	%Button.offset_top = -96.0 if with_cancel else -53.0
	%Button.offset_bottom = -57.0 if with_cancel else -14.0
	body.size.y = 84.0 if with_cancel else 124.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		%Title.text = tr(_title_source)
		%ButtonLabel.text = tr(_accept_source)
		cancel_button.text = tr("Cancel")

func popup_centered(_minimum_size := Vector2i.ZERO) -> void:
	show()
	_layout_panel()

func get_ok_button() -> Button:
	return %Button

func get_panel_rect() -> Rect2:
	return background.get_global_rect()
