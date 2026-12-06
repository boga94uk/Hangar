extends RefCounted
class_name LanAddress

static func ipv4s(include_loopback: bool = false) -> PackedStringArray:
	var found := PackedStringArray()
	for raw in IP.get_local_addresses():
		if not _is_ipv4(raw):
			continue
		if raw.begins_with("169.254."):
			continue
		if raw.begins_with("127.") and not include_loopback:
			continue
		if not found.has(raw):
			found.append(raw)
	return found

static func advertise_ips() -> PackedStringArray:
	var ips := ipv4s(false)
	ips.append("127.0.0.1")
	var ranked: Array[String] = []
	for ip in ips:
		ranked.append(ip)
	ranked.sort_custom(func(a: String, b: String) -> bool:
		return rank(a) < rank(b)
	)
	var out := PackedStringArray()
	for ip in ranked:
		if not out.has(ip):
			out.append(ip)
	return out

static func choose(advertised: PackedStringArray) -> String:
	var mine := ipv4s(false)
	# Same computer: the advertised LAN address is our own. Loopback reaches the host
	# even when a firewall or missing hairpin blocks that LAN address.
	for ip in advertised:
		if mine.has(ip):
			for loopback in advertised:
				if loopback.begins_with("127."):
					return loopback
			break
	var best := ""
	var best_rank := 100
	for ip in advertised:
		if ip.is_empty() or not _same_subnet(ip, mine):
			continue
		var place := rank(ip)
		if place < best_rank:
			best = ip
			best_rank = place
	if best != "":
		return best
	for ip in advertised:
		if ip.is_empty() or ip.begins_with("127."):
			continue
		if best == "" or rank(ip) < rank(best):
			best = ip
	if best != "":
		return best
	if advertised.size() > 0:
		return advertised[0]
	return ""

static func rank(ip: String) -> int:
	if ip.begins_with("192.168."):
		return 0
	if ip.begins_with("10."):
		return 1
	if _is_172_private(ip):
		return 2
	if ip.begins_with("127."):
		return 9
	return 5

static func parse_host(text: String) -> Dictionary:
	var raw := text.strip_edges()
	var host := raw
	var port := 49001
	if raw.count(":") == 1:
		var parts := raw.split(":")
		host = parts[0].strip_edges()
		port = int(parts[1])
	if port <= 0 or port > 65535:
		port = 49001
	return {"host": host, "port": port}

static func _is_ipv4(ip: String) -> bool:
	if ip.contains(":"):
		return false
	var parts := ip.split(".")
	if parts.size() != 4:
		return false
	for part in parts:
		if not part.is_valid_int():
			return false
		var n := int(part)
		if n < 0 or n > 255:
			return false
	return true

static func _is_172_private(ip: String) -> bool:
	if not ip.begins_with("172."):
		return false
	var parts := ip.split(".")
	if parts.size() < 2:
		return false
	var second := int(parts[1])
	return second >= 16 and second <= 31

static func _same_subnet(ip: String, mine: PackedStringArray) -> bool:
	var a := ip.split(".")
	if a.size() != 4:
		return false
	for local_ip in mine:
		var b := local_ip.split(".")
		if b.size() == 4 and a[0] == b[0] and a[1] == b[1] and a[2] == b[2]:
			return true
	return false
