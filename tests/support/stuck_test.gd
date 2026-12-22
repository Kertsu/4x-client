extends Logger
## Ends the run when a test fails with a script error again and again.
##
## Such an error ends the function it is in, and whoever tries that function until it works never
## stops. No frame passes any more then, and the errors fill the disk.

## A test that gets over an error, or has a few of them, stays far below.
const MOST_ERRORS := 1000

var _errors := 0
## The reason. By the end it is far above.
var _first_error: String


func _init(gut: GutMain) -> void:
	gut.start_test.connect(func(_name: String) -> void: _errors = 0)


## Godot calls it for every error.
func _log_error(
	_function: String,
	file: String,
	line: int,
	code: String,
	rationale: String,
	_editor_notify: bool,
	error_type: int,
	_backtraces: Array[ScriptBacktrace]
) -> void:
	if error_type != ERROR_TYPE_SCRIPT:
		return

	_errors += 1
	if _errors == 1:
		_first_error = "%s (%s:%d)" % [rationale if rationale else code, file, line]
	elif _errors > MOST_ERRORS:
		printerr("The last test doesn't stop failing, so the run ends here. It began with:")
		printerr(_first_error)
		OS.kill(OS.get_process_id())
