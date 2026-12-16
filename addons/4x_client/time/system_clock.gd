extends "clock.gd"
## The time on the phone or computer the game runs on.

const MS_PER_SECOND := 1000.0


func ticks_ms() -> int:
	return Time.get_ticks_msec()


func wall_ms() -> int:
	return int(Time.get_unix_time_from_system() * MS_PER_SECOND)


## It goes on while the game is paused, and at the same pace in slow motion.
func alarm_in(seconds: float) -> Alarm:
	var tree: SceneTree = Engine.get_main_loop()
	var alarm := Alarm.new()
	tree.create_timer(seconds, true, false, true).timeout.connect(alarm.ring)
	return alarm
