extends RefCounted
class_name NetTransport

# Seam for every connection the room can use.
# LanTransport is shared GDScript and runs on Windows and Android.
# The same calls are what a later macOS, iOS, Bluetooth, or Wi-Fi Direct
# plugin fills in. The room never mentions a socket type.

func id() -> String:
	return ""

func title() -> String:
	return ""

func detail() -> String:
	return ""

func is_available() -> bool:
	return false

func unavailable_reason() -> String:
	return "This connection is not available in this build."

func is_hosting() -> bool:
	return false

func host(_info: Dictionary) -> Error:
	return ERR_UNAVAILABLE

func join_ip(_address: String, _port: int) -> Error:
	return ERR_UNAVAILABLE

func set_advertisement(_info: Dictionary) -> void:
	pass

func start_browse() -> void:
	pass

func stop_browse() -> void:
	pass

func rooms() -> Array:
	return []

func browse_note() -> String:
	return ""

func poll(_delta: float) -> void:
	pass

func close() -> void:
	pass
