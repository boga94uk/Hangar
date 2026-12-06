extends NetTransport
class_name BluetoothWifiDirectTransport

# Follow-on transport, the combined path used by StarDroid:
# discover and pair over Bluetooth, then move the room onto Wi-Fi Direct
# when the radio can carry it. The room calls the same host, join, and
# browse methods. Not active in this build, and not yet run on hardware.

func id() -> String:
	return "bluetooth_wifi_direct"

func title() -> String:
	return "Bluetooth + Wi-Fi Direct"

func detail() -> String:
	return "Discover over Bluetooth, then carry the room on Wi-Fi Direct. This build has the room calls ready and does not carry that plugin yet."

func is_available() -> bool:
	return false

func unavailable_reason() -> String:
	return "Bluetooth + Wi-Fi Direct is not active in this build. Choose Wi-Fi network to play on this device."

func host(_info: Dictionary) -> Error:
	return ERR_UNAVAILABLE

func join_ip(_address: String, _port: int) -> Error:
	return ERR_UNAVAILABLE

func start_browse() -> void:
	pass
