extends Node

signal session_connected
signal session_failed
signal peer_arrived(id: int)
signal peer_left(id: int)
signal host_gone

var transport_id := "lan"
var _transport: NetTransport
var _bound := false

func _ready() -> void:
	_bind_multiplayer()
	select_transport(transport_id)

func _process(delta: float) -> void:
	if _transport:
		_transport.poll(delta)

func select_transport(next_id: String) -> void:
	if _transport:
		_transport.close()
	transport_id = next_id
	_transport = TransportCatalog.create(next_id)

func current() -> NetTransport:
	return _transport

func available() -> bool:
	return _transport != null and _transport.is_available()

func unavailable_reason() -> String:
	if _transport == null:
		return "No connection is selected."
	return _transport.unavailable_reason()

func is_hosting() -> bool:
	return _transport != null and _transport.is_hosting()

func host_room(info: Dictionary) -> Error:
	if not available():
		return ERR_UNAVAILABLE
	return _transport.host(info)

func join(address: String, port: int) -> Error:
	if not available():
		return ERR_UNAVAILABLE
	return _transport.join_ip(address, port)

func update_advertisement(info: Dictionary) -> void:
	if _transport:
		_transport.set_advertisement(info)

func start_browse() -> void:
	if _transport:
		_transport.start_browse()

func stop_browse() -> void:
	if _transport:
		_transport.stop_browse()

func rooms() -> Array:
	if _transport == null:
		return []
	return _transport.rooms()

func browse_note() -> String:
	if _transport == null:
		return ""
	return _transport.browse_note()

func local_addresses() -> PackedStringArray:
	return LanAddress.advertise_ips()

func close() -> void:
	if _transport:
		_transport.close()

func _bind_multiplayer() -> void:
	if _bound:
		return
	_bound = true
	multiplayer.connected_to_server.connect(func() -> void:
		_tighten(1)
		session_connected.emit()
	)
	multiplayer.connection_failed.connect(func() -> void:
		session_failed.emit()
	)
	multiplayer.peer_connected.connect(func(id: int) -> void:
		_tighten(id)
		peer_arrived.emit(id)
	)
	multiplayer.peer_disconnected.connect(func(id: int) -> void:
		peer_left.emit(id)
	)
	multiplayer.server_disconnected.connect(func() -> void:
		host_gone.emit()
	)

func _tighten(id: int) -> void:
	var mp := multiplayer.multiplayer_peer
	if mp == null or not mp.has_method("get_peer"):
		return
	var endpoint: Object = mp.call("get_peer", id)
	if endpoint != null and endpoint.has_method("set_timeout"):
		endpoint.call("set_timeout", 32, 1000, 3000)
