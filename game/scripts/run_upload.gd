extends Node
## Autoload „RunUpload“: schickt Run-Protokolle anonym an das Formular (RunShare), aber nur, wenn
## der Spieler zugestimmt hat (Einstellung share_logs). Beim Start und nach jedem Run-Ende geht
## alles raus, was noch nicht gesendet ist; ohne Netz bleibt es liegen und kommt beim nächsten Mal.
## Im Editor wird nichts gesendet (keine Testdaten in der Tabelle).

const TIMEOUT := 20.0

var _busy := false


func _ready() -> void:
	flush.call_deferred()


## Alles Offene senden, nacheinander. Bricht beim ersten Fehler ab (später erneut).
func flush() -> void:
	if _busy or not RunShare.enabled() or OS.has_feature("editor"):
		return
	_busy = true
	for path: String in RunShare.pending():
		if not await _send(path):
			break
		RunShare.mark_sent(path)
	_busy = false


func _send(path: String) -> bool:
	var value := RunShare.payload(RunLog.export_text(path), UpdateCheck.current_version(), OS.get_name())
	if value == "":
		return true  # unlesbar: nicht ewig erneut versuchen
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT
	add_child(http)
	var headers := ["Content-Type: application/x-www-form-urlencoded", "User-Agent: Hullbound"]
	if http.request(RunShare.FORM_URL, headers, HTTPClient.METHOD_POST, RunShare.body(value)) != OK:
		http.queue_free()
		return false
	var res: Array = await http.request_completed  # [result, code, headers, body]
	http.queue_free()
	return res[0] == HTTPRequest.RESULT_SUCCESS and res[1] == 200
