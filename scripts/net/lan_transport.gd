extends NetTransport
class_name LanTransport

const GAME_PORT := 49001
const DISCOVERY_PORT := 49002
const MAGIC := "HANGAR1"

var _peer: ENetMultiplayerPeer
var _beacon := PacketPeerUDP.new()
var _listen := PacketPeerUDP.new()
var _beacon_open := false
var _listen_open := false
var _hosting := false
var _browsing := false
var _info := {}
var _rooms := {}
var _beacon_wait := 0.0
var _note := ""
var _multicast := AndroidMulticast.new()

func id() -> String:
	return "lan"

func title() -> String:
	return "Wi-Fi network"

func detail() -> String:
	return "Same Wi-Fi or a device hotspot. Either device can host. Nearby rooms appear on their own, or you can type an address."

func is_available() -> bool:
	return true

func unavailable_reason() -> String:
	return ""

func is_hosting() -> bool:
	return _hosting and _peer != null

func host(info: Dictionary) -> Error:
	close()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(GAME_PORT, 3)
	if err != OK:
		_peer = null
		return err
	_install_peer()
	_info = info.duplicate(true)
	_info["port"] = GAME_PORT
	_hosting = true
	_open_beacon()
	_multicast.acquire()
	_note = _multicast.note
	_send_beacon()
	return OK

func join_ip(address: String, port: int) -> Error:
	close()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(address, port)
	if err != OK:
		_peer = null
		return err
	_install_peer()
	_multicast.acquire()
	return OK

func set_advertisement(info: Dictionary) -> void:
	_info = info.duplicate(true)
	_info["port"] = GAME_PORT

func start_browse() -> void:
	_browsing = true
	_rooms.clear()
	if not _listen_open:
		var err := _listen.bind(DISCOVERY_PORT)
		if err != OK:
			_note = "Discovery is busy on this device. Type the host address instead."
			return
		_listen.set_broadcast_enabled(true)
		_listen_open = true
		_note = ""
	_multicast.acquire()
	if _multicast.note != "":
		_note = _multicast.note

func stop_browse() -> void:
	_browsing = false
	_close_listen()

func rooms() -> Array:
	var list: Array = []
	for key in _rooms.keys():
		list.append((_rooms[key] as Dictionary).duplicate(true))
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("host", "")) < str(b.get("host", ""))
	)
	return list

func browse_note() -> String:
	return _note

func poll(delta: float) -> void:
	if _hosting:
		_beacon_wait -= delta
		if _beacon_wait <= 0.0:
			_beacon_wait = 0.45
			_send_beacon()
	if _listen_open:
		_read_listen()
	_expire_rooms()

func close() -> void:
	_hosting = false
	_browsing = false
	_close_beacon()
	_close_listen()
	_multicast.release()
	var closing := _peer
	_peer = null
	var tree := Engine.get_main_loop() as SceneTree
	if tree and closing != null and tree.get_multiplayer().multiplayer_peer == closing:
		tree.get_multiplayer().multiplayer_peer = null
	if closing != null:
		closing.close()

func _install_peer() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		tree.get_multiplayer().multiplayer_peer = _peer

func _open_beacon() -> void:
	if _beacon_open:
		return
	var err := _beacon.bind(0)
	if err != OK:
		_note = "The room is open, but it could not announce itself. The other pilot can still join with your address."
		return
	_beacon.set_broadcast_enabled(true)
	_beacon_open = true

func _close_beacon() -> void:
	if _beacon_open:
		_beacon.close()
		_beacon_open = false

func _close_listen() -> void:
	if _listen_open:
		_listen.close()
		_listen_open = false

func _send_beacon() -> void:
	if not _beacon_open or _info.is_empty():
		return
	var packet := _encode(_info)
	var targets: Array[String] = ["255.255.255.255", "127.0.0.1"]
	for ip in LanAddress.advertise_ips():
		if ip.begins_with("127."):
			continue
		var parts := ip.split(".")
		if parts.size() == 4:
			var directed := "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]
			if not targets.has(directed):
				targets.append(directed)
	for target in targets:
		_beacon.set_dest_address(target, DISCOVERY_PORT)
		_beacon.put_packet(packet)

func _encode(info: Dictionary) -> PackedByteArray:
	var host_name := str(info.get("host", "Pilot")).replace("|", "")
	var game_name := str(info.get("game", "")).replace("|", "")
	var ips: PackedStringArray = info.get("ips", LanAddress.advertise_ips())
	var text := "%s|%s|%s|%d|%d|%d|%s|%s|%s" % [
		MAGIC,
		str(info.get("room_id", "")),
		host_name,
		int(info.get("players", 1)),
		int(info.get("max", 2)),
		int(info.get("port", GAME_PORT)),
		str(info.get("phase", "open")),
		game_name,
		",".join(ips),
	]
	return text.to_utf8_buffer()

func _read_listen() -> void:
	while _listen.get_available_packet_count() > 0:
		var bytes := _listen.get_packet()
		var text := bytes.get_string_from_utf8()
		_ingest(text)

func _ingest(text: String) -> void:
	var parts := text.split("|")
	if parts.size() < 9 or parts[0] != MAGIC:
		return
	var room_id := parts[1]
	if room_id == "":
		return
	if str(_info.get("room_id", "")) == room_id:
		return
	var ips := PackedStringArray()
	for raw in parts[8].split(","):
		var ip := raw.strip_edges()
		if ip != "":
			ips.append(ip)
	_rooms[room_id] = {
		"room_id": room_id,
		"host": parts[2],
		"players": int(parts[3]),
		"max": int(parts[4]),
		"port": int(parts[5]),
		"phase": parts[6],
		"game": parts[7],
		"ips": ips,
		"address": LanAddress.choose(ips),
		"seen": Time.get_ticks_msec(),
	}

func _expire_rooms() -> void:
	var now := Time.get_ticks_msec()
	var stale: Array[String] = []
	for key in _rooms.keys():
		if now - int(_rooms[key]["seen"]) > 2200:
			stale.append(str(key))
	for key in stale:
		_rooms.erase(key)
