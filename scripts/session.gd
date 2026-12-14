extends Node

signal changed
signal snapshot_received(data)
signal decisions_received(turn, decided)

const MatchGame = preload("res://scripts/match.gd")
const DEFAULT_PORT = 24636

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
var _members = [{}, {}, {}, {}]
# Seats the room host handed to the CPU; their entry in _members stays empty.
var _cpu_slots = [false, false, false, false]
var _cpu_level = MatchGame.CPU_DEFAULT_LEVEL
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


func start_solo(depth: int, cpu_level: int = MatchGame.CPU_DEFAULT_LEVEL) -> void:
	_close_client()
	player_slot = 0
	mode = "solo"
	_begin_match(depth, [false, true, true, true], cpu_level)


func host_server(port: int, code: String) -> int:
	var peer = NetworkedMultiplayerENet.new()
	var error = peer.create_server(port, 8)
	if error != OK:
		return error
	_server = true
	mode = "server"
	room_code = code.to_upper()
	if room_code.empty():
		room_code = _random_token(3).to_upper()
	get_tree().network_peer = peer
	print("DEEP RELAY  UDP %d  /  ROOM %s" % [port, room_code])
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


func set_depth(value: int) -> void:
	if mode == "online":
		rpc_id(1, "_request_depth", value)


func set_slot_cpu(slot: int, cpu: bool) -> void:
	if mode == "online":
		rpc_id(1, "_request_slot_cpu", slot, cpu)


func set_cpu_level(value: int) -> void:
	if mode == "online":
		rpc_id(1, "_request_cpu_level", value)


func toggle_ready() -> void:
	if mode == "online":
		rpc_id(1, "_request_ready")


func return_after_match() -> void:
	if mode == "online":
		rpc_id(1, "_request_lobby")
	else:
		leave()


func send_action(number: int, turn: int, action: Dictionary) -> void:
	_sequence += 1
	if mode == "solo" and match_game != null:
		if match_game.submit(player_slot, number, turn, _sequence, action, OS.get_ticks_msec()):
			_publish_decisions()
	elif mode == "online":
		rpc_id(1, "_request_action", number, turn, _sequence, action)


func _begin_match(depth: int, cpu_slots: Array, cpu_level: int) -> void:
	_match_number += 1
	var game = MatchGame.new()
	var now = OS.get_ticks_msec()
	if not game.begin(depth, _match_number, cpu_slots, now, cpu_level):
		if _server:
			for member in _members:
				if not member.empty():
					member.ready = false
			_publish_lobby("ダンジョン生成に失敗しました")
		else:
			mode = "menu"
			_set_message("ダンジョン生成に失敗しました")
		return
	match_game = game
	now = OS.get_ticks_msec()
	game.deadline = now + MatchGame.TURN_MS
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
	for member in _members:
		public_slots.append(null if member.empty() else member.ready)
	for peer_id in _peer_slots:
		rpc_id(peer_id, "_receive_lobby", {"slot": _peer_slots[peer_id], "depth": _depth,
			"ready": public_slots, "cpu": _cpu_slots, "cpu_level": _cpu_level, "code": room_code, "message": status})


func _connected() -> void:
	rpc_id(1, "_request_join", room_code, _token)


func _connection_failed() -> void:
	_close_client()
	mode = "menu"
	_set_message("接続が切れました。同じ招待コードで再接続できます。")


func _close_client() -> void:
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


master func _request_join(code, token) -> void:
	var peer_id = get_tree().get_rpc_sender_id()
	if not _server or _peer_slots.has(peer_id):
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
		for i in range(_members.size()):
			if _members[i].empty() and not _cpu_slots[i]:
				slot = i
				_members[i] = {"token": _random_token(16), "ready": false}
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
	if slot < 0 or slot >= _members.size() or not _members[slot].empty() or _cpu_slots[slot] == cpu:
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


master func _request_ready() -> void:
	var peer_id = get_tree().get_rpc_sender_id()
	if not _server or match_game != null or not _peer_slots.has(peer_id):
		return
	var member = _members[_peer_slots[peer_id]]
	member.ready = not member.ready
	for i in range(_members.size()):
		if not _cpu_slots[i] and (_members[i].empty() or not _members[i].ready):
			_publish_lobby()
			return
	_begin_match(_depth, _cpu_slots.duplicate(), _cpu_level)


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


puppet func _receive_token(token: String) -> void:
	_token = token


puppet func _receive_lobby(data: Dictionary) -> void:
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
