extends RefCounted
class_name TransportCatalog

static func ids() -> PackedStringArray:
	return PackedStringArray(["lan", "hotspot"])

static func create(transport_id: String) -> NetTransport:
	if transport_id == "hotspot":
		return load("res://scripts/net/hotspot_transport.gd").new()
	return LanTransport.new()
