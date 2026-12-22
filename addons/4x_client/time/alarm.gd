extends RefCounted
## Rings once, unless it is cancelled before that.

signal rang

var _is_over := false


## Rings now, so an alarm set for later is cut short.
func ring() -> void:
	if _is_over:
		return

	_is_over = true
	rang.emit()


func cancel() -> void:
	_is_over = true
