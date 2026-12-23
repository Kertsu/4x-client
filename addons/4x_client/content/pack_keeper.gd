extends RefCounted
## Keeps the pack the same as the server's, for a source that wants that.
##
## The server names its files in a manifest, each by the hash of what is in it. Only those that the
## phone doesn't have are read. The pack changes when all of them are in, and not before, so nobody
## ever sees a mix of two.
##
## While the server is being replaced by a newer one, the manifest can come from one of them and the
## answer about a file from the other, which doesn't have it. Then it begins again.

const Access := preload("../connection/access.gd")
const Answer := preload("../connection/answer.gd")
const Clock := preload("../time/clock.gd")
const Courier := preload("../connection/courier.gd")
const Pack := preload("../pack/pack.gd")
const PackManifest := preload("../pack/pack_manifest.gd")
const PackSource := preload("../pack/pack_source.gd")
const PackStore := preload("../pack/pack_store.gd")
const ReceivedPack := preload("../pack/received_pack.gd")
const Request := preload("../connection/request.gd")
const Sha256 := preload("../shared/sha256.gd")
const Stopwatch := preload("../time/stopwatch.gd")

const MANIFEST_PATH := "/content/manifest"
const FILE_PATH := "/content/files/%s"

## A player whose pack works doesn't wait longer than this for a newer one. What was read by then is
## kept, so the next time goes on from there.
const PATIENCE_SECONDS := 10.0

const MOST_TRIES := 5
const RETRY_DELAY_SECONDS := 1.0

const WRONG_PACK_FILE := "WRONG_PACK_FILE"
## What another try can make good.
const PASSING: Array[String] = ["UNKNOWN_PACK_FILE", WRONG_PACK_FILE]

## The one pack that everybody goes by. It is always this object, also when the server has another
## pack.
var pack: Pack

var _courier: Courier
var _clock: Clock
## Null for a source that is the pack by itself.
var _store: PackStore
## Of the server's pack, when `pack` is that and `_store` has it. Null while it is the one that the
## game came with, or there was no room for it.
var _manifest: PackManifest
## Whether the last try only failed because the server said nothing about it, or has no time now.
var _has_no_answer := false
var _alarm: Clock.Alarm


func _init(courier: Courier, clock: Clock, source: PackSource, address: String) -> void:
	_courier = courier
	_clock = clock
	_store = source.find_store(address)
	pack = Pack.new(source)
	if not _store:
		return

	# Said also when the server's is used, or nobody would know before that one fails.
	if not pack.problems.is_empty():
		push_error("4x-client can't read the game's own pack: %s" % "\n".join(pack.problems))
	var kept := ReceivedPack.find_in(_store)
	var newer := Pack.new(kept) if kept else null
	if newer and newer.problems.is_empty():
		pack = newer
		_manifest = kept.manifest


## Whether there is a pack to play by, or a server that can give one.
func can_start() -> bool:
	return pack.problems.is_empty() or _store != null


## Brings the pack up to the server's. The player has to be let in by then. It is refused when the
## server lets the player go on no more, and when there is no pack to play by. As long as there is
## one, everything else that goes wrong only leaves it as it is.
func catch_up() -> FourXResult:
	if not _store:
		return FourXResult.success()

	var has_pack := pack.problems.is_empty()
	var access := _courier.access
	var waiting := Stopwatch.new(_clock)
	var result: FourXResult
	for attempt: int in MOST_TRIES:
		if attempt > 0:
			_alarm = _clock.alarm_in(RETRY_DELAY_SECONDS)
			await _alarm.rang
			_alarm = null
			if _courier.access != access:
				return FourXResult.refusal(FourXResult.NO_ANSWER)
		result = await _try_once(waiting if has_pack else null)
		if result.ok or _courier.access != access:
			return result
		if result.reason not in PASSING:
			break

	var why := "4x-client can't use the server's pack: %s %s" % [result.reason, result.message]
	if has_pack:
		push_warning(why)
		return FourXResult.success()
	if _has_no_answer:
		return result
	return FourXResult.refusal(
		FourXResult.PACK_UNREADABLE, "\n".join(pack.problems + ([why] as Array[String]))
	)


## For when the player leaves: `catch_up` doesn't wait for its next try any more.
func wait_no_more() -> void:
	if _alarm:
		_alarm.ring()


## Without `waiting`, there is time for as long as the server answers.
func _try_once(waiting: Stopwatch) -> FourXResult:
	_has_no_answer = false
	var answer := await _ask(MANIFEST_PATH, waiting)
	if not answer.is_ok():
		return _refusal_of(answer)

	var problems: Array[String] = []
	var manifest := PackManifest.of(answer.body, problems)
	if not problems.is_empty():
		return FourXResult.refusal(FourXResult.ANSWER_UNREADABLE, problems[0])
	if _manifest and manifest.keys == _manifest.keys:
		# Also drops what an earlier try has left behind.
		_store.keep_manifest(manifest)
		return FourXResult.success()

	return await _change_to(manifest, waiting)


func _change_to(manifest: PackManifest, waiting: Stopwatch) -> FourXResult:
	var files: Dictionary[String, PackedByteArray] = {}
	var is_stored := true
	for path: String in manifest.keys:
		var key := manifest.keys[path]
		files[key] = _store.find_file(key)
		if files[key].is_empty():
			var answer := await _ask(FILE_PATH % key, waiting)
			if not answer.is_ok():
				return _refusal_of(answer)
			if Sha256.of(answer.bytes) != key:
				return FourXResult.refusal(WRONG_PACK_FILE, path)
			files[key] = answer.bytes
			# After the first one that doesn't work, the others would only say the same.
			is_stored = is_stored and _store.keep_file(key, answer.bytes)

	var newer := Pack.new(ReceivedPack.new(manifest, files))
	if not newer.problems.is_empty():
		return FourXResult.refusal(FourXResult.PACK_UNREADABLE, "\n".join(newer.problems))

	is_stored = is_stored and _store.keep_manifest(manifest)
	if not is_stored:
		push_error("4x-client can't store the server's pack, so the next start reads it again.")
	_manifest = manifest if is_stored else null
	pack.replace_with(newer)
	return FourXResult.success()


func _refusal_of(answer: Answer) -> FourXResult:
	_has_no_answer = not answer.is_final() or answer.status == Answer.TOO_MANY_REQUESTS
	return FourXResult.refusal(answer.code(), answer.message())


func _ask(path: String, waiting: Stopwatch) -> Answer:
	var seconds := Courier.PATIENCE_SECONDS
	if waiting:
		seconds = PATIENCE_SECONDS - waiting.seconds()
		if seconds <= 0.0:
			return Answer.none()

	return await _courier.deliver(Request.read(path), seconds)
