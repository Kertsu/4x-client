extends RefCounted
## Who asks to join the player's alliance, and what each of them shows.
##
## The server's list has only ids, so everybody's profile is read too, the oldest request first. All
## of it is read only while somebody asks for the list.

## The server says that the player is in no alliance.
signal found_nobody_in

const Answer := preload("../connection/answer.gd")
const Clock := preload("../time/clock.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const PartKeeper := preload("../part/part_keeper.gd")
const ProfileReader := preload("../profile/profile_reader.gd")
const RequestList := preload("request_list.gd")

const PATH := "alliance/requests"

var _keeper: PartKeeper

## Null until somebody asks for the list, so that a game without one reads nothing.
var _list: KeptAnswer
## Of everybody on the list.
var _profiles: ProfileReader


func _init(keeper: PartKeeper, clock: Clock) -> void:
	_keeper = keeper
	_profiles = ProfileReader.new(keeper, clock)
	keeper.stopped.connect(forget)


## Whether the server has told who asks. If not, or if that may be old, it is read.
func is_known() -> bool:
	if not _list:
		_list = _keeper.keep(PATH, RequestList.of)
		_list.follows_pack = false
		_list.taken.connect(_on_taken)
		_list.reader.answered.connect(_on_answered)
	return _list.ask() != null


## Everybody who asks, oldest first. Whose profile isn't known yet has no name. What may be old is
## read. Only for a player in an alliance: the server refuses it to the others.
func ask() -> Array[FourXJoinRequest]:
	is_known()
	var list: RequestList = _list.find_state()
	var seen: Array[FourXJoinRequest] = []
	if not list:
		return seen

	_profiles.ask(list.base_ids())
	for request: FourXJoinRequest in list.requests:
		seen.append(request.seen_with(_profiles.find(request.base_id)))
	return seen


## Says that somebody on the list may have been let in.
func outdate() -> void:
	if _list:
		_list.outdate()


## Forgets everything, because the player is in another alliance, in none, or gone.
func forget() -> void:
	if _list:
		_keeper.let_go(_list)
	_list = null
	_profiles.forget()


## Whoever isn't on the list any more was let in or turned away, or has given up.
func _on_taken(list: RequestList) -> void:
	_profiles.keep_only(list.base_ids())


func _on_answered(answer: Answer) -> void:
	if answer.is_final() and answer.code() == "NOT_IN_ALLIANCE":
		found_nobody_in.emit()
