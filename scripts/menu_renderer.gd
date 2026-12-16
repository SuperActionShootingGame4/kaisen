extends Reference


static func draw_menu(ui) -> void:
	if ui.rect_position.y + ui.Layout.MENU_AREA.position.y >= 44:
		ui._label(Vector2(48, 222), ui._title(), 22, ui.TEXT)
	ui._panel(Rect2(48, 238, 420, 536))
	ui._panel(Rect2(490, 238, 662, 536))
	var online = ui.session.mode == "online"
	if online or (ui.session.mode == "menu" and ui.menu_tab == "solo"):
		var slot = ui.session.lobby.slot if online else 0
		var id = ui._menu_characters()[slot]
		ui._button(Rect2(659, 244, 323, 40), "", "characters", ui.choosing_character)
		ui._draw_character(ui, id, Rect2(668, 250, 32, 32), Vector2.DOWN, ui.ActorAnimation.Pose.IDLE)
		ui._label(Vector2(702, 271), ("閉じる" if ui.choosing_character else "キャラ選択") + "  /  " + ui.Catalog.CHARACTERS[id][0], 17, ui.BG if ui.choosing_character else ui.TEXT)
		if ui.choosing_character:
			ui._draw_characters(slot, online)
		elif online:
			ui._draw_seats()
		else:
			ui._draw_preview()
	else:
		ui._draw_preview()
	if ui.session.mode == "online":
		ui._draw_lobby()
	elif ui.session.mode == "connecting":
		ui._label(Vector2(75, 317), ui.session.message, 24, ui.CYAN)
		ui._button(Rect2(75, 356, 190, ui.BUTTON_HEIGHT), "接続を中止", "leave")
	else:
		ui._button(Rect2(75, 264, 120, ui.BUTTON_HEIGHT), "CPU対戦", "solo_tab", ui.menu_tab == "solo")
		ui._button(Rect2(203, 264, 126, ui.BUTTON_HEIGHT), "オンライン", "online_tab", ui.menu_tab == "online")
		ui._button(Rect2(337, 264, 104, ui.BUTTON_HEIGHT), "RETRO", "monochrome", ui.session.monochrome)
		ui._label(Vector2(75, 405), "プレイヤー名", 18, ui.MUTED)
		if ui.menu_tab == "solo":
			ui._draw_player_count(ui.player_count, 330, true, ui.MatchGame.MIN_PLAYERS)
			ui._depth_selector(ui.local_depth, ui.SOLO_DEPTH_TOP, true)
			ui._draw_cpu_levels(ui.cpu_level, 543, true)
			ui._draw_turn_seconds(ui.turn_seconds, 612, true)
			ui._button(Rect2(75, 664, 366, 54), "ビルに潜入する", "solo_start", true)
			if ui.session.message.empty():
				ui._label(Vector2(75, 752), "十字キーで移動  タップで攻撃  長押しで情報" if ui.touch else "hjkl yubnで移動  Zで攻撃  WASDで道具  Eで装備", 18, ui.MUTED)
		else:
			ui._label(Vector2(75, 366), "プライベートルーム", 25)
			ui._label(Vector2(75, 492), "サーバーアドレス", 18, ui.MUTED)
			ui._label(Vector2(75, 571), "招待コード", 18, ui.MUTED)
			ui._button(Rect2(75, 658, 366, 53), "ルームに参加", "join", true)
	if not ui.session.message.empty() and ui.session.mode != "connecting":
		ui._label(Vector2(62, 764), ui.session.message, 16, ui.GOLD)


static func draw_results(ui) -> void:
	ui._label(Vector2(273, 204), "試合結果", 22)
	ui._panel(ui.Layout.RESULTS_AREA)
	var title = "引き分け" if ui.state.winner < 0 else "%s が機密情報を奪取" % ui.state.names[ui.state.winner]
	var title_size = min(39, int(39 * 584 / ui._font(39).get_string_size(title).x))
	ui._label(Vector2(308, 283), title, title_size, ui.CYAN)
	ui._label(Vector2(309, 323), "最高到達階とレベル", 19, ui.MUTED)
	ui.draw_line(Vector2(307, 350), Vector2(893, 350), ui.LINE)
	if ui.state.players.size() > ui.FULL_ROWS:
		# Two columns of eight: seat, name, level, highest floor, and a star for the winner.
		for player in ui.state.players:
			var i = player.id
			var x = 308 + int(i / 8) * 296
			var y = 380 + (i % 8) * 27
			ui._draw_player_sprite(ui, i, Vector2(x, y - 15), 1)
			ui._label(Vector2(x + 20, y), "P%d" % (i + 1), 15, ui.PLAYER_COLORS[i], true)
			var who = "あなた" if i == ui.state.slot else ui._nickname(i)
			if who.empty() and player.cpu:
				who = "CPU"
			ui._label(Vector2(x + 58, y), ui._fit_text(who, 13, 104), 13, ui.CYAN if i == ui.state.winner else ui.TEXT)
			ui._label(Vector2(x + 168, y), "Lv%d" % player.level, 14, ui.MUTED, true)
			ui._label(Vector2(x + 214, y), "%dF" % player.floor, 14, ui.TEXT, true)
			if ui.state.winner == i:
				ui._label(Vector2(x + 254, y), "勝者", 14, ui.CYAN)
	for player in ui.state.players if ui.state.players.size() <= ui.FULL_ROWS else []:
		var i = player.id
		var y = 394 + i * 49
		ui._draw_player_sprite(ui, i, Vector2(308, y - 22), 2)
		ui._label(Vector2(352, y), "P%d" % (i + 1), 21, ui.PLAYER_COLORS[i], true)
		ui._label(Vector2(390, y), ui._fit_text(ui._nickname(i), 15, 244), 15, ui.TEXT)
		ui._label(Vector2(640, y), "あなた" if i == ui.state.slot else ("CPU" if player.cpu else ""), 19, ui.MUTED)
		ui._label(Vector2(708, y), "Lv%d" % player.level, 20, ui.MUTED, true)
		ui._label(Vector2(773, y), "%dF" % player.floor, 20, ui.TEXT, true)
		if ui.state.winner == i:
			ui._label(Vector2(848, y), "勝者", 21, ui.CYAN)
	ui._button(Rect2(308, 610, 325, 52), "ルームへ戻る" if ui.session.mode == "online" else "メニューへ戻る", "results_back", true)
