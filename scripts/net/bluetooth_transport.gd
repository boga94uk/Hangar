extends NetTransport
class_name BluetoothTransport

# Follow-on transport. A platform plugin owns discovery, the pairing
# check, and the socket. The room already calls host, join, and browse.
# Not active in this build, and not yet run on hardware.

func id() -> String:
	return "bluetooth"

func title() -> String:
	return "Bluetooth"

func detail() -> String:
	return "Find a nearby phone over Bluetooth. This build has the room calls ready and does not carry a Bluetooth plugin yet."

func is_available() -> bool:
	return false

func unavailable_reason() -> String:
	return "Bluetooth is not active in this build. Choose Wi-Fi network to play on this device."

func host(_info: Dictionary) -> Error:
	return ERR_UNAVAILABLE

func join_ip(_address: String, _port: int) -> Error:
	return ERR_UNAVAILABLE

func start_browse() -> void:
	pass
