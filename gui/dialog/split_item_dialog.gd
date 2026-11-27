extends Dialog
class_name SplitItemDialog

var item: NumberItem
var _amount_edited := false

func _notification(what: int) -> void:
	super._notification(what)
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		%ButtonLabel.text = tr("Split")
		if Item.is_live(item):
			%ItemLabel.text = tr(item.get_item_name())

func _ready() -> void:
	super._ready()
	%ButtonLabel.text = tr("Split")
	%SpinBox.get_line_edit().theme_type_variation = &"QuantityInput"
	%SpinBox.get_line_edit().text_changed.connect(_on_amount_edited)

func _on_amount_edited(_text: String) -> void:
	_amount_edited = true

func _focus_default() -> void:
	if is_visible_in_tree():
		%SpinBox.get_line_edit().grab_focus()

func cancel() -> void:
	item = null
	_amount_edited = false
	super.cancel()

func show_dialog(value: NumberItem) -> void:
	if not Item.is_live(value) or not value.resource.stackable or value.number < 2:
		return
	item = value
	%ItemLabel.text = tr(item.get_item_name())
	%SpinBox.max_value = item.number - 1
	%SpinBox.value = item.number / 2
	_amount_edited = false
	%ItemIcon.texture = item.resource.slot_icon
	visible = true
	%SpinBox.get_line_edit().grab_focus()

func button_action() -> void:
	if not Item.is_live(item) or not item.resource.stackable or item.number < 2:
		cancel()
		return
	if _amount_edited:
		%SpinBox.apply()
	var amount := clampi(int(%SpinBox.value), 1, item.number - 1)
	visible = false
	confirmed.emit(amount)
	item = null
