@abstract class_name FourXPart
extends RefCounted
## A subject of its own beside the base, such as [FourXDailyReward].
##
## Every part works the same way. It answers at once from what it knows. When it knows nothing yet,
## or what it knows may be old, a question also makes it read that again in the background, and
## [signal changed] tells when it has. So ask again whenever the screen should be right, for example
## four times a second. A part nobody asks sends nothing, except [FourXVip], and
## [FourXAlliances] while the player builds.
##
## Before [method FourXClient.sign_in] and after [method FourXClient.sign_out] it knows nothing, and
## every answer is 0 or empty. Without a connection it keeps what it knows. At
## [signal FourXClient.pack_changed] most parts begin anew.

## There may be something new to show, because the part has read its subject. You can connect to it
## before signing in, once for as long as the client lives.
signal changed

const PartKeeper := preload("part_keeper.gd")

var _keeper: PartKeeper


func _init(keeper: PartKeeper) -> void:
	_keeper = keeper
	_keeper.changed.connect(changed.emit)


## False until the server has answered, after [method FourXClient.sign_in] and for most parts also
## after [signal FourXClient.pack_changed].
func is_known() -> bool:
	return _keeper.is_known()
