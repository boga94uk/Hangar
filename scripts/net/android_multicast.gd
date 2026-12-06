extends RefCounted
class_name AndroidMulticast

# Android drops incoming UDP broadcasts unless the process holds a
# WifiManager.MulticastLock. Manual address join does not need it.

var _lock: Object
var note := ""

func acquire() -> void:
	note = ""
	if OS.get_name() != "Android":
		return
	if not Engine.has_singleton("AndroidRuntime"):
		note = "Nearby rooms need the Android runtime plugin on this build. Join by address still works."
		return
	var runtime: Object = Engine.get_singleton("AndroidRuntime")
	var context: Object = runtime.call("getApplicationContext")
	if context == null:
		note = "This device did not share its Wi-Fi service. Join by address."
		return
	var wifi: Object = context.call("getSystemService", "wifi")
	if wifi == null:
		note = "This device did not share its Wi-Fi service. Join by address."
		return
	_lock = wifi.call("createMulticastLock", "hangar-discovery")
	if _lock == null:
		note = "Nearby discovery could not take the Wi-Fi lock. Join by address."
		return
	_lock.call("setReferenceCounted", false)
	_lock.call("acquire")

func release() -> void:
	if _lock != null:
		_lock.call("release")
		_lock = null
