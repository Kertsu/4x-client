extends RefCounted
## What time it is on the server, worked out from its answers alone. The phone's own clock has no
## part in it, so it can be wrong or be changed while playing.

const Clock := preload("clock.gd")

var _clock: Clock
var _ahead_of_ticks_ms := 0
var _has_learned := false


func _init(clock: Clock) -> void:
	_clock = clock


## Learns from an answer that says it was `server_ms` on the server. That was somewhere between
## sending the request and receiving the answer, both in ticks.
##
## The time it starts from is the earliest that fits, and every answer narrows it down. So it is
## never ahead of the server: what has ended here has ended there too.
func learn(server_ms: int, sent_ticks_ms: int, received_ticks_ms: int) -> void:
	var earliest := server_ms - received_ticks_ms
	var latest := server_ms - sent_ticks_ms
	_ahead_of_ticks_ms = clampi(_ahead_of_ticks_ms, earliest, latest) if _has_learned else earliest
	_has_learned = true


## The time on the server, in Unix milliseconds. Before the first answer it means nothing.
func now_ms() -> int:
	return _clock.ticks_ms() + _ahead_of_ticks_ms
