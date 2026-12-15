extends Node

signal chat_received(number, line)
signal changed
signal snapshot_received(data)
signal decisions_received(turn, decided)

const MatchGame = preload("res://scripts/match.gd")
const DEFAULT_PORT = 24636

const CHAT_LIMIT = 64
const NAME_LIMIT = 16
const PROFILE_PATH = "user://player.cfg"
var _preferred_character = -1
var _requested_character = -1
var player_name = ""
# RETRO mode: shows the screen in the four green shades of an old handheld LCD.
var monochrome = false
# A character for every possible seat; only the first seats of a match use theirs.
var characters = range(MatchGame.MAX_PLAYERS)
var mode = "menu"
var message = ""
var lobby = {}
var room_code = ""
var player_slot = -1
var match_game = null

var _server = false
var _depth = MatchGame.MIN_DEPTH
var _match_number = 0
var _sequence = 0
var _members = []
# Seats the room host handed to the CPU; their entry in _members stays empty.
var _cpu_slots = []
# Seats in use; the room host chooses between MatchGame.MIN_PLAYERS and MatchGame.MAX_PLAYERS.
var _player_count = MatchGame.DEFAULT_PLAYERS
var _cpu_level = MatchGame.CPU_DEFAULT_LEVEL
var _turn_seconds = MatchGame.DEFAULT_TURN_SECONDS
var _peer_slots = {}
var _token = ""
var _endpoint = ""
var _connection_deadline = 0
var _paused_at = 0


func _ready() -> void:
	get_tree().connect("connected_to_server", self, "_connected")
	get_tree().connect("connection_failed", self, "_connection_failed")
	get_tree().connect("server_disconnected", self, "_connection_failed")
	get_tree().connect("network_peer_disconnected", self, "_peer_left")


func _process(_delta: float) -> void:
	var now = OS.get_ticks_msec()
	if mode == "connecting" and now >= _connection_deadline:
		_connection_failed()
	if match_game != null and match_game.advance(now):
		_publish_state(now)


# A phone stops the app when it goes to the background; a solo match resumes with the time it had left.
func _notification(what: int) -> void:
	if what == MainLoop.NOTIFICATION_APP_PAUSED:
		_paused_at = OS.get_ticks_msec()
	elif what == MainLoop.NOTIFICATION_APP_RESUMED and _paused_at > 0:
		var now = OS.get_ticks_msec()
		if mode == "solo" and match_game != null and not match_game.finished:
			match_game.deadline += now - _paused_at
			_publish_state(now)
		_paused_at = 0


static func clean_name(value: String) -> String:
	var result = ""
	for ch in value.strip_edges():
		var code = ch.ord_at(0)
		if code >= 32 and code != 127 and not (code >= 0x200b and code <= 0x202e):
			result += ch
		if result.length() == NAME_LIMIT:
			break
	return result.strip_edges()


func load_profile() -> void:
	var profile = ConfigFile.new()
	if profile.load(PROFILE_PATH) != OK:
		return
	monochrome = profile.get_value("display", "monochrome", false) == true
	var nickname = profile.get_value("player", "name", "")
	if typeof(nickname) == TYPE_STRING:
		player_name = clean_name(nickname)
	var key = profile.get_value("player", "character", "")
	for id in range(MatchGame.Catalog.CHARACTERS.size()):
		if typeof(key) == TYPE_STRING and MatchGame.Catalog.CHARACTERS[id][1] == key:
			_assign_character(0, id)
			_preferred_character = id
			break


func _save_profile() -> void:
	var profile = ConfigFile.new()
	profile.set_value("player", "name", player_name)
	profile.set_value("display", "monochrome", monochrome)
	if _preferred_character >= 0:
		profile.set_value("player", "character", MatchGame.Catalog.CHARACTERS[_preferred_character][1])
	if profile.save(PROFILE_PATH) != OK:
		push_warning("プレイヤー設定を保存できませんでした")


func set_player_name(value: String) -> void:
	var nickname = clean_name(value)
	if nickname != player_name:
		player_name = nickname
		_save_profile()


func set_monochrome(value: bool) -> void:
	if value != monochrome:
		monochrome = value
		_save_profile()


func _remember_character(id: int) -> void:
	if id != _preferred_character and _assign_character(0, id):
		_preferred_character = id
		_save_profile()


func _init() -> void:
	for _i in range(MatchGame.MAX_PLAYERS):
		_members.append({})
		_cpu_slots.append(false)


func _names() -> Array:
	var names = []
	for i in range(MatchGame.MAX_PLAYERS):
		var nickname = ""
		if _server and not _members[i].empty():
			nickname = _members[i].nickname
		elif not _server and i == 0:
			nickname = clean_name(player_name)
		names.append("P%d" % (i + 1) if nickname.empty() else nickname)
	return names


# You take the first seat and the CPU all the others.
func start_solo(depth: int, cpu_level: int = MatchGame.CPU_DEFAULT_LEVEL,
		turn_seconds: int = MatchGame.DEFAULT_TURN_SECONDS, count: int = MatchGame.DEFAULT_PLAYERS) -> void:
	_close_client()
	player_slot = 0
	mode = "solo"
	var cpu_slots = [false]
	for _i in range(clamp(count, MatchGame.MIN_PLAYERS, MatchGame.MAX_PLAYERS) - 1):
		cpu_slots.append(true)
	_begin_match(depth, cpu_slots, cpu_level, turn_seconds)


func host_server(port: int, code: String) -> int:
	var peer = NetworkedMultiplayerENet.new()
	# Every seat can hold a person, with room for a few who reconnect or are turned away.
	var error = peer.create_server(port, MatchGame.MAX_PLAYERS + 4)
	if error != OK:
		return error
	_server = true
	mode = "server"
	room_code = code.to_upper()
	if room_code.empty():
		room_code = _random_token(3).to_upper()
	get_tree().network_peer = peer
	print("%s ver%s  UDP %d  /  ROOM %s" % [ProjectSettings.get_setting("application/config/name"),
		ProjectSettings.get_setting("application/config/version"), port, room_code])
	return OK


func join(address: String, code: String) -> void:
	var host = address.strip_edges()
	var port = DEFAULT_PORT
	var parts = host.rsplit(":", true, 1)
	if parts.size() == 2:
		if not parts[1].is_valid_integer():
			_set_message("ポート番号を確認してください")
			return
		host = parts[0]
		port = int(parts[1])
	if host.empty() or port < 1 or port > 65535 or code.strip_edges().empty():
		_set_message("サーバーと招待コードを入力してください")
		return
	_close_client()
	if _endpoint != address or room_code != code.strip_edges().to_upper():
		_token = ""
	_endpoint = address
	room_code = code.strip_edges().to_upper()
	var peer = NetworkedMultiplayerENet.new()
	if peer.create_client(host, port) != OK:
		_connection_failed()
		return
	mode = "connecting"
	message = "接続中…"
	_connection_deadline = OS.get_ticks_msec() + 7000
	get_tree().network_peer = peer
	emit_signal("changed")


func leave() -> void:
	_close_client()
	match_game = null
	mode = "menu"
	message = ""
	emit_signal("changed")


func select_character(id: int) -> void:
	if mode == "online":
		_requested_character = id
		rpc_id(1, "_request_character", id)
	elif mode == "menu":
		_remember_character(id)


# Empty seats and CPUs can swap with the requester. Human choices are reserved.
func _assign_character(slot: int, id: int) -> bool:
	if id < 0 or id >= MatchGame.Catalog.CHARACTERS.size():
		return false
	var owner = characters.find(id)
	if owner == slot:
		return true
	if owner != -1:
		if not _members[owner].empty():
			return false
		characters[owner] = characters[slot]
	characters[slot] = id
	return true


master func _request_character(id) -> void:
	var peer_id = get_tree().get_rpc_sender_id()
	if not _server or match_game != null or not _peer_slots.has(peer_id) or typeof(id) != TYPE_INT:
		return
	var slot = _peer_slots[peer_id]
	if _members[slot].ready:
		return
	if _assign_character(slot, id):
		_publish_lobby()
	else:
		_publish_lobby("そのキャラクターは選択できません")


func set_depth(value: int) -> void:
	if mode == "online":
		rpc_id(1, "_request_depth", value)


func set_slot_cpu(slot: int, cpu: bool) -> void:
	if mode == "online":
		rpc_id(1, "_request_slot_cpu", slot, cpu)


func set_cpu_level(value: int) -> void:
	if mode == "online":
		rpc_id(1, "_request_cpu_level", value)


func set_player_count(value: int) -> void:
	if mode == "online":
		rpc_id(1, "_request_player_count", value)


func set_turn_seconds(value: int) -> void:
	if mode == "online":
		rpc_id(1, "_request_turn_seconds", value)


func toggle_ready() -> void:
	if mode == "online":
		rpc_id(1, "_request_ready")


func return_after_match() -> void:
	if mode == "online":
		rpc_id(1, "_request_lobby")
	else:
		leave()


func send_chat(number: int, text: String) -> void:
	if mode == "solo":
		_post_chat(number, player_slot, text)
	elif mode == "online":
		rpc_id(1, "_request_chat", number, text)


master func _request_chat(number, text) -> void:
	var peer_id = get_tree().get_rpc_sender_id()
	if not _server or not _peer_slots.has(peer_id):
		return
	if typeof(number) == TYPE_INT and typeof(text) == TYPE_STRING:
		_post_chat(number, _peer_slots[peer_id], text)


func _post_chat(number: int, slot: int, text: String) -> void:
	if match_game == null or match_game.finished or number != match_game.number:
		return
	if text.length() > CHAT_LIMIT:
		return
	var body = text.replace("\r", " ").replace("\n", " ").replace("\t", " ").strip_edges()
	if body.empty():
		return
	var line = {"text": match_game.names[slot] + "：" + body, "slot": slot}
	for player in match_game.players:
		MatchGame.append_log(player.log, line)
	# Avoid re-sending the turn snapshot, which would reset animations and input.
	if _server:
		for peer_id in _peer_slots:
			rpc_id(peer_id, "_receive_chat", number, line)
	else:
		emit_signal("chat_received", number, line)


puppet func _receive_chat(number: int, line: Dictionary) -> void:
	emit_signal("chat_received", number, line)


func send_action(number: int, turn: int, action: Dictionary) -> void:
	_sequence += 1
	if mode == "solo" and match_game != null:
		if match_game.submit(player_slot, number, turn, _sequence, action, OS.get_ticks_msec()):
			_publish_decisions()
	elif mode == "online":
		rpc_id(1, "_request_action", number, turn, _sequence, action)


# Spends a stat point from a level-up; it takes no turn.
func send_growth(number: int, key: String) -> void:
	if mode == "solo" and match_game != null:
		if match_game.grow(player_slot, number, key):
			_publish_decisions()
	elif mode == "online":
		rpc_id(1, "_request_growth", number, key)


func _begin_match(depth: int, cpu_slots: Array, cpu_level: int, turn_seconds: int) -> void:
	_match_number += 1
	var game = MatchGame.new()
	var now = OS.get_ticks_msec()
	if not game.begin(depth, _match_number, cpu_slots, now, cpu_level, turn_seconds):
		if _server:
			for member in _members:
				if not member.empty():
					member.ready = false
			_publish_lobby("ビルの生成に失敗しました")
		else:
			mode = "menu"
			_set_message("ビルの生成に失敗しました")
		return
	game.names = _names()
	game.characters = characters.duplicate()
	match_game = game
	now = OS.get_ticks_msec()
	game.deadline = now + game.turn_ms
	_publish_state(now)


func _publish_state(now: int) -> void:
	if _server:
		for peer_id in _peer_slots:
			rpc_id(peer_id, "_receive_state", match_game.floor_view(_peer_slots[peer_id], now))
	else:
		emit_signal("snapshot_received", match_game.floor_view(player_slot, now))


# Tells everyone who has decided, but not what they chose.
func _publish_decisions() -> void:
	var decided = match_game.decisions()
	if _server:
		for peer_id in _peer_slots:
			rpc_id(peer_id, "_receive_decisions", match_game.turn, decided)
	else:
		emit_signal("decisions_received", match_game.turn, decided)


func _publish_lobby(status: String = "") -> void:
	var public_slots = []
	var names = _names()
	for member in _members:
		public_slots.append(null if member.empty() else member.ready)
	for peer_id in _peer_slots:
		rpc_id(peer_id, "_receive_lobby", {"slot": _peer_slots[peer_id], "depth": _depth,
			"names": names, "characters": characters, "ready": public_slots, "cpu": _cpu_slots, "cpu_level": _cpu_level, "turn_seconds": _turn_seconds, "count": _player_count, "code": room_code, "message": status})


func _connected() -> void:
	rpc_id(1, "_request_join", room_code, _token, player_name, _preferred_character)


func _connection_failed() -> void:
	_close_client()
	mode = "menu"
	_set_message("接続が切れました。同じ招待コードで再接続できます。")


func _close_client() -> void:
	_requested_character = -1
	var peer = get_tree().network_peer
	if not _server and peer != null:
		peer.close_connection()
		get_tree().network_peer = null


func _set_message(value: String) -> void:
	message = value
	emit_signal("changed")


func _peer_left(peer_id: int) -> void:
	if not _server or not _peer_slots.has(peer_id):
		return
	var slot = _peer_slots[peer_id]
	_peer_slots.erase(peer_id)
	if match_game == null:
		_members[slot] = {}
		_publish_lobby()
	else:
		match_game.absent[slot] = true
		_publish_decisions()


func _random_token(size: int) -> String:
	return Crypto.new().generate_random_bytes(size).hex_encode()


master func _request_join(code, token, nickname, preferred = -1) -> void:
	var peer_id = get_tree().get_rpc_sender_id()
	if not _server or _peer_slots.has(peer_id) or typeof(nickname) != TYPE_STRING:
		return
	if code != room_code:
		rpc_id(peer_id, "_receive_rejection", "招待コードが一致しません")
		return
	var slot = -1
	if match_game != null:
		for i in range(_members.size()):
			if not _members[i].empty() and _members[i].token == token and not _peer_slots.values().has(i):
				slot = i
				break
	else:
		for i in range(_player_count):
			if _members[i].empty() and not _cpu_slots[i]:
				slot = i
				if typeof(preferred) == TYPE_INT and preferred >= 0:
					_assign_character(i, preferred)
				_members[i] = {"token": _random_token(16), "ready": false, "nickname": clean_name(nickname)}
				break
	if slot == -1:
		rpc_id(peer_id, "_receive_rejection", "ルームが満員か、対戦中です")
		return
	_peer_slots[peer_id] = slot
	rpc_id(peer_id, "_receive_token", _members[slot].token)
	if match_game == null:
		_publish_lobby()
	else:
		match_game.absent.erase(slot)
		_publish_decisions()
		rpc_id(peer_id, "_receive_state", match_game.floor_view(slot, OS.get_ticks_msec()))


# Only the connected player with the lowest seat number changes the room settings.
func _from_host() -> bool:
	var peer_id = get_tree().get_rpc_sender_id()
	return _server and match_game == null and _peer_slots.has(peer_id) \
		and _peer_slots[peer_id] == _peer_slots.values().min()


master func _request_depth(value) -> void:
	if not _from_host() or typeof(value) != TYPE_INT:
		return
	if value >= MatchGame.MIN_DEPTH and value <= MatchGame.MAX_DEPTH and value != _depth:
		_depth = value
		_publish_lobby()


master func _request_slot_cpu(slot, cpu) -> void:
	if not _from_host() or typeof(slot) != TYPE_INT or typeof(cpu) != TYPE_BOOL:
		return
	if slot < 0 or slot >= _player_count or not _members[slot].empty() or _cpu_slots[slot] == cpu:
		return
	_cpu_slots[slot] = cpu
	# Everyone confirms the new line-up, so switching a seat never starts the match by itself.
	for member in _members:
		if not member.empty():
			member.ready = false
	_publish_lobby()


master func _request_cpu_level(value) -> void:
	if not _from_host() or typeof(value) != TYPE_INT:
		return
	if value >= MatchGame.CPU_MIN_LEVEL and value <= MatchGame.CPU_MAX_LEVEL and value != _cpu_level:
		_cpu_level = value
		_publish_lobby()


# Seats with a person in them stay, so the count never drops below the last one taken.
master func _request_player_count(value) -> void:
	if not _from_host() or typeof(value) != TYPE_INT or value == _player_count:
		return
	if value < MatchGame.MIN_PLAYERS or value > MatchGame.MAX_PLAYERS or value < lowest_player_count():
		return
	_player_count = value
	for member in _members:
		if not member.empty():
			member.ready = false
	_publish_lobby()


# The fewest seats that still keep every person in the room.
func lowest_player_count() -> int:
	var count = MatchGame.MIN_PLAYERS
	for i in range(_members.size()):
		if not _members[i].empty():
			count = i + 1
	return count


master func _request_turn_seconds(value) -> void:
	if not _from_host() or not MatchGame.valid_turn_seconds(value):
		return
	if value != _turn_seconds:
		_turn_seconds = value
		_publish_lobby()


master func _request_ready() -> void:
	var peer_id = get_tree().get_rpc_sender_id()
	if not _server or match_game != null or not _peer_slots.has(peer_id):
		return
	var member = _members[_peer_slots[peer_id]]
	member.ready = not member.ready
	for i in range(_player_count):
		if not _cpu_slots[i] and (_members[i].empty() or not _members[i].ready):
			_publish_lobby()
			return
	_begin_match(_depth, _cpu_slots.slice(0, _player_count - 1), _cpu_level, _turn_seconds)


master func _request_lobby() -> void:
	var peer_id = get_tree().get_rpc_sender_id()
	if not _server or not _peer_slots.has(peer_id) or match_game == null or not match_game.finished:
		return
	match_game = null
	for i in range(_members.size()):
		if _peer_slots.values().has(i):
			_members[i].ready = false
		else:
			_members[i] = {}
	_publish_lobby()


master func _request_action(number, turn, sequence, action) -> void:
	var peer_id = get_tree().get_rpc_sender_id()
	if not _server or match_game == null or not _peer_slots.has(peer_id):
		return
	if typeof(number) == TYPE_INT and typeof(turn) == TYPE_INT and typeof(sequence) == TYPE_INT and typeof(action) == TYPE_DICTIONARY:
		if match_game.submit(_peer_slots[peer_id], number, turn, sequence, action, OS.get_ticks_msec()):
			_publish_decisions()


master func _request_growth(number, key) -> void:
	var peer_id = get_tree().get_rpc_sender_id()
	if not _server or match_game == null or not _peer_slots.has(peer_id):
		return
	if typeof(number) == TYPE_INT and typeof(key) == TYPE_STRING:
		if match_game.grow(_peer_slots[peer_id], number, key):
			_publish_decisions()


puppet func _receive_token(token: String) -> void:
	_token = token


puppet func _receive_lobby(data: Dictionary) -> void:
	# Only a confirmed manual selection replaces the preference, never a fallback.
	var assigned = data.characters[data.slot]
	if _requested_character == assigned:
		_remember_character(assigned)
		_requested_character = -1
	if mode == "connecting" and _preferred_character >= 0 and assigned != _preferred_character:
		data.message = "保存したキャラは使用中のため、別のキャラで参加しました"
	mode = "online"
	lobby = data
	player_slot = data.slot
	message = data.message
	emit_signal("changed")


puppet func _receive_state(data: Dictionary) -> void:
	mode = "online"
	player_slot = data.slot
	message = ""
	emit_signal("snapshot_received", data)


puppet func _receive_decisions(turn: int, decided: Array) -> void:
	emit_signal("decisions_received", turn, decided)


puppet func _receive_rejection(reason: String) -> void:
	_close_client()
	mode = "menu"
	_set_message(reason)
