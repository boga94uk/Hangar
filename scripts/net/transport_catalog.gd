extends RefCounted
class_name TransportCatalog

static func ids() -> PackedStringArray:
	return PackedStringArray(["bluetooth", "bluetooth_wifi_direct", "lan"])

static func create(transport_id: String) -> NetTransport:
	match transport_id:
		"lan":
			return LanTransport.new()
		"bluetooth":
			return BluetoothTransport.new()
		"bluetooth_wifi_direct":
			return BluetoothWifiDirectTransport.new()
		_:
			return BluetoothTransport.new()
