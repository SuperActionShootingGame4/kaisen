extends ConfirmationDialog

# Asks for one enemy out of a searchable list and sends its number.

signal picked(id)

var search = LineEdit.new()
var list = ItemList.new()
var entries = []


func _init():
	resizable = true
	get_ok().text = "選択"
	get_cancel().text = "やめる"
	var box = VBoxContainer.new()
	add_child(box)
	search.placeholder_text = "番号・名前・技で検索"
	search.clear_button_enabled = true
	search.connect("text_changed", self, "_filter")
	box.add_child(search)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.connect("item_activated", self, "_activated")
	box.add_child(list)
	connect("confirmed", self, "_confirm")


# items: [number, text] each.
func ask(title: String, items: Array, current: int = -1) -> void:
	window_title = title
	entries = items
	search.text = ""
	_filter("", current)
	popup_centered(Vector2(560, 520))
	search.grab_focus()


func _filter(text: String, current: int = -1) -> void:
	list.clear()
	for entry in entries:
		if text.empty() or entry[1].findn(text) >= 0:
			list.add_item(entry[1])
			list.set_item_metadata(list.get_item_count() - 1, entry[0])
			if entry[0] == current:
				list.select(list.get_item_count() - 1)
	if not list.is_anything_selected() and list.get_item_count() > 0:
		list.select(0)
	list.ensure_current_is_visible()


func _activated(_index: int) -> void:
	hide()
	_confirm()


func _confirm() -> void:
	if list.is_anything_selected():
		emit_signal("picked", list.get_item_metadata(list.get_selected_items()[0]))
