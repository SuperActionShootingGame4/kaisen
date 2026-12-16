extends Reference


static func draw_game(ui) -> void:
	ui.draw_rect(Rect2(ui.board - Vector2(1, 1), ui.view * ui.CELL + Vector2(2, 2)), ui.DEEP)
	ui.draw_rect(Rect2(ui.board - Vector2(1, 1), ui.view * ui.CELL + Vector2(2, 2)), ui.LINE, false)
	ui._draw_status(ui.Layout.status_bounds(ui.board, ui.safe, ui.view * ui.CELL))
	if ui.equip_open:
		# Covers the map and the buttons, but not the health on the left.
		ui._shift(Vector2(ui.screen.x - ui.safe.y - 756, (ui.screen.y - 574) * 0.5).round() - ui.BOARD + Vector2(1, 1))
		ui._draw_equipment()
		ui._shift(Vector2.ZERO)
		return
	ui._draw_buttons(ui.Layout.controls_bounds(ui.screen, ui.board, ui.safe, ui.view * ui.CELL))
	if ui._choosing_growth():
		for i in range(ui.GROWTH_STEPS.size()):
			ui.actions.append({"bounds": ui._growth_cell(ui.GROWTH_STEPS[i]), "intent": "grow_%d" % i})
	elif not ui.candidates.empty():
		ui._register_candidates()
	ui.popup_layer.update()


static func draw_board(ui) -> void:
	if ui.state.empty() or ui.state.finished:
		return
	ui.overlay.draw_set_transform_matrix(ui.map_transform)
	for field in ui.state.fields:
		var at = ui._tile_origin(field.pos)
		if field.kind=="vendor":
			ui._draw_marker(ui.overlay,at,ui.CELL,ui.GOLD,"shop")
		elif field.kind=="bait":
			ui._draw_icon({"kind":"gear","gear":"railgun"},at+Vector2(10,10),2)
		else:
			var colors = {"wet":ui.CYAN,"grass":Color.green,"毒":Color.purple,"sleep":Color.blue,"acid":Color.yellow,
				"blast":Color("#ff7a2e")}
			var color = colors.get(field.kind,ui.RED)
			color.a = 0.65 if field.kind=="warning" else (0.5 if field.kind=="blast" else 0.28)
			ui.overlay.draw_rect(Rect2(at,Vector2(ui.CELL,ui.CELL)),color)
	if ui.state.entry != null:
		ui._draw_marker(ui.overlay, ui._tile_origin(ui.state.entry), ui.CELL, ui.ENTRY, "in")
	if ui.state.exit != null:
		ui._draw_marker(ui.overlay, ui._tile_origin(ui.state.exit), ui.CELL, ui.CYAN if ui.state.visible.has(ui.state.exit) else Color("#437a7c"),
			"gate" if ui.state.floor == ui.state.depth else "up")
	if ui.state.shop != null:
		ui._draw_marker(ui.overlay, ui._tile_origin(ui.state.shop), ui.CELL, ui.GOLD, "shop")
	for trap in ui.state.traps:
		var tint = Color.white if ui.state.visible.has(trap.pos) else Color(0.55, 0.6, 0.68)
		ui.overlay.draw_texture_rect(ui.icons[trap.kind], Rect2(ui._tile_origin(trap.pos) + Vector2(4, 4),
			Vector2(ui.ICON_SIZE, ui.ICON_SIZE) * 3), false, tint)
	ui._draw_loot()
	var tile = ui._mouse_tile()
	var attack = []
	if ui.state.hp > 0 and ui.candidates.empty():
		attack = ui._attack_options(tile)
		if not ui.walk_route.empty():
			ui._draw_walk_route(ui.walk_route, ui.GOLD if ui.walk_blocked else ui.CYAN)
		elif attack.empty() and ui._points_to_floor(tile):
			ui._draw_walk_route(ui._plan_route(tile), Color(0.38, 0.91, 0.84, 0.64))
	var elapsed = ui._turn_elapsed()
	for actor in ui.state.actors:
		if actor.npc:
			ui._draw_enemy(actor, elapsed)
	var sprites = {}
	for actor in ui.state.actors:
		if not actor.npc:
			sprites[actor.id] = ui.map_transform.xform(ui._draw_player(actor, elapsed))
	var target_player = -1
	if not attack.empty():
		for actor in ui.state.actors:
			if not actor.npc and actor.pos == tile:
				target_player = actor.id
		if target_player == -1:
			ui.overlay.draw_rect(ui._actor_hitbox(tile).grow(2), ui.RED, false, 2)
	ui._draw_sight_mask()
	# Keep text at its normal size as more tiles come into view.
	ui.overlay.draw_set_transform_matrix(Transform2D.IDENTITY)
	ui._draw_log()
	var occupied = sprites.values()
	for id in sprites:
		var label = ui._name_bounds(sprites[id], ui.state.names[id], occupied)
		occupied.append(label)
		if id == target_player:
			ui.overlay.draw_line(Vector2(label.position.x, label.end.y), label.end, ui.RED, 2)
		ui.overlay.draw_string(ui.player_name_font, label.position + Vector2(2, 13), ui.state.names[id], ui.PLAYER_COLORS[id])
	for actor in ui.state.actors:
		ui._draw_hits(actor, elapsed)
