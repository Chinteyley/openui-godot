class_name OpenUIGatewayClient
extends Node

signal chunk_received(delta: String)
signal stream_completed(full_text: String)
signal stream_failed(error_message: String)

@export var endpoint_host: String = "api.thesys.dev"
@export var endpoint_port: int = 443
@export var endpoint_path: String = "/v1/chat/completions"
@export var use_tls: bool = true
@export var model_name: String = "openai/gpt-5"

var _http: HTTPClient
var _active: bool = false
var _request_sent: bool = false
var _headers: PackedStringArray
var _body: String = ""
var _sse_buf: String = ""
var _accumulated: String = ""

func stream_completion(api_key: String, system_prompt: String, user_prompt: String) -> void:
	cancel()
	_http = HTTPClient.new()
	var tls_opts := TLSOptions.client() if use_tls else null
	var err := _http.connect_to_host(endpoint_host, endpoint_port, tls_opts)
	if err != OK:
		stream_failed.emit("Connection error: %d" % err)
		return
	_headers = PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer " + api_key,
		"Accept: text/event-stream",
	])
	_body = JSON.stringify({
		"model": model_name,
		"stream": true,
		"messages": [
			{"role": "system", "content": system_prompt},
			{"role": "user", "content": user_prompt},
		],
	})
	_active = true
	_request_sent = false
	_sse_buf = ""
	_accumulated = ""

func cancel() -> void:
	_active = false
	if _http != null:
		_http.close()
		_http = null

func _process(_delta: float) -> void:
	if not _active or _http == null:
		return
	_http.poll()
	var status := _http.get_status()
	match status:
		HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_RESOLVING:
			return
		HTTPClient.STATUS_CONNECTED:
			if not _request_sent:
				_request_sent = true
				var err := _http.request(HTTPClient.METHOD_POST, endpoint_path, _headers, _body)
				if err != OK:
					_active = false
					stream_failed.emit("HTTP request error: %d" % err)
			else:
				_active = false
				stream_completed.emit(_accumulated)
		HTTPClient.STATUS_REQUESTING:
			return
		HTTPClient.STATUS_BODY:
			if _http.get_response_code() >= 400:
				var err_bytes := _http.read_response_body_chunk()
				_active = false
				stream_failed.emit("HTTP %d: %s" % [_http.get_response_code(), err_bytes.get_string_from_utf8()])
				return
			var chunk := _http.read_response_body_chunk()
			if chunk.size() > 0:
				_consume_sse(chunk.get_string_from_utf8())
		HTTPClient.STATUS_DISCONNECTED:
			_active = false
			stream_completed.emit(_accumulated)
		_:
			_active = false
			stream_failed.emit("HTTPClient status error: %d" % status)

func _consume_sse(data: String) -> void:
	_sse_buf += data
	while true:
		var nl := _sse_buf.find("\n")
		if nl == -1:
			break
		var line := _sse_buf.substr(0, nl).strip_edges()
		_sse_buf = _sse_buf.substr(nl + 1)
		if not line.begins_with("data:"):
			continue
		var payload := line.substr(5).strip_edges()
		if payload == "[DONE]":
			_active = false
			stream_completed.emit(_accumulated)
			return
		var obj = JSON.parse_string(payload)
		if typeof(obj) == TYPE_DICTIONARY and obj.has("choices") and obj["choices"].size() > 0:
			var delta_obj: Dictionary = obj["choices"][0].get("delta", {})
			var text_part = delta_obj.get("content", null)
			if typeof(text_part) == TYPE_STRING and not text_part.is_empty():
				_accumulated += text_part
				chunk_received.emit(text_part)
