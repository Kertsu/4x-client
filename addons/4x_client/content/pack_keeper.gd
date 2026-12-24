extends RefCounted
## Keeps the pack the same as the server's, for a source that wants that.
##
## The server names its files in a manifest, each by the hash of what is in it. Only those that the
## phone doesn't have are read. The pack changes when all of them are in, and not before, so nobody
## ever sees a mix of two.
##
## While the server is being replaced by a newer one, the manifest can come from one of them and the
## answer about a file from the other, which doesn't have it. Then it begins again.
##
## This is about signing in. While the player is in, `pack_follower.gd` uses the same steps.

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
## The server's name for `pack`. Empty while it is the one that the game came with.
var used_hash := ""
## The name of the pack that the last `catch_up` replaced. Empty when it replaced none.
var hash_before := ""
## Whether the server said in the last `catch_up` that `pack` is the one it has.
var is_caught_up := false
## What the last `catch_up` couldn't use. Null when nothing went wrong, or the server didn't even
## say which pack it has.
var failed: Candidate

var _courier: Courier
var _clock: Clock
## Null for a source that is the pack by itself.
var _store: PackStore
## Whether `_store` has `pack`. There may have been no room.
var _is_stored := false
var _alarm: Clock.Alarm


## A pack of the server on its way here. Every try has one of its own, so that one that was
## overtaken leaves nothing behind.
class Candidate:
	extends RefCounted
	## How it went so far.
	var result := FourXResult.success()
	## Whether it only failed because the server said nothing about it, or has no time now.
	var has_no_answer := false
	## Null as long as the server hasn't said what is in it.
	var manifest: PackManifest
	## Null as long as something of it is missing.
	var pack: Pack
	var is_stored := false

	func fail(reason: String, message: String) -> void:
		result = FourXResult.refusal(reason, message)

	func fail_with(answer: Answer) -> void:
		has_no_answer = not answer.is_final() or answer.status == Answer.TOO_MANY_REQUESTS
		fail(answer.code(), answer.message())

	## The server's name for it.
	func pack_hash() -> String:
		return manifest.pack_hash if manifest else ""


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
		used_hash = kept.manifest.pack_hash
		_is_stored = true


## Whether the pack should be the server's.
func follows_server() -> bool:
	return _store != null


## Whether there is a pack to play by, or a server that can give one.
func can_start() -> bool:
	return pack.problems.is_empty() or follows_server()


## Brings the pack up to the server's. The player has to be let in by then. It is refused when the
## server lets the player go on no more, and when there is no pack to play by. As long as there is
## one, everything else that goes wrong only leaves it as it is.
func catch_up() -> FourXResult:
	if not _store:
		return FourXResult.success()

	failed = null
	hash_before = ""
	is_caught_up = false
	var has_pack := pack.problems.is_empty()
	var access := _courier.access
	var waiting := Stopwatch.new(_clock)
	var candidate: Candidate
	for attempt: int in MOST_TRIES:
		if attempt > 0:
			_alarm = _clock.alarm_in(RETRY_DELAY_SECONDS)
			await _alarm.rang
			_alarm = null
			if _courier.access != access:
				return FourXResult.refusal(FourXResult.NO_ANSWER)
		candidate = await _catch_up_once(waiting if has_pack else null)
		is_caught_up = candidate.result.ok
		if is_caught_up or _courier.access != access:
			return candidate.result
		if candidate.result.reason not in PASSING:
			break

	if candidate.manifest:
		failed = candidate
	var result := candidate.result
	var why := "4x-client can't use the server's pack: %s %s" % [result.reason, result.message]
	if has_pack:
		push_warning(why)
		return FourXResult.success()
	if candidate.has_no_answer:
		return result
	return FourXResult.refusal(
		FourXResult.PACK_UNREADABLE, "\n".join(pack.problems + ([why] as Array[String]))
	)


## For when the player leaves: `catch_up` doesn't wait for its next try any more.
func wait_no_more() -> void:
	if _alarm:
		_alarm.ring()


## Whether the server answered the last time.
func is_online() -> bool:
	return _courier.is_online


## Asks the server which pack it has. Without `waiting`, there is time for as long as the server
## answers. That is the same for `fetch`.
func ask(waiting: Stopwatch = null) -> Candidate:
	var candidate := Candidate.new()
	var answer := await _read(MANIFEST_PATH, waiting)
	if not answer.is_ok():
		candidate.fail_with(answer)
		return candidate

	var problems: Array[String] = []
	var manifest := PackManifest.of(answer.body, problems)
	if problems.is_empty():
		candidate.manifest = manifest
	else:
		candidate.fail(FourXResult.ANSWER_UNREADABLE, problems[0])
	return candidate


## Gets all of the pack that `ask` was told of. Nobody goes by it before `use`.
func fetch(candidate: Candidate, waiting: Stopwatch = null) -> void:
	var manifest := candidate.manifest
	var files: Dictionary[String, PackedByteArray] = {}
	var is_stored := true
	for path: String in manifest.keys:
		var key := manifest.keys[path]
		files[key] = _store.find_file(key)
		if files[key].is_empty():
			var answer := await _read(FILE_PATH % key, waiting)
			if not answer.is_ok():
				candidate.fail_with(answer)
				return
			if Sha256.of(answer.bytes) != key:
				candidate.fail(WRONG_PACK_FILE, path)
				return
			files[key] = answer.bytes
			# After the first one that doesn't work, the others would only say the same.
			is_stored = is_stored and _store.keep_file(key, answer.bytes)

	var newer := Pack.new(ReceivedPack.new(manifest, files))
	if not newer.problems.is_empty():
		candidate.fail(FourXResult.PACK_UNREADABLE, "\n".join(newer.problems))
		return

	candidate.is_stored = is_stored and _store.keep_manifest(manifest)
	if not candidate.is_stored:
		push_error("4x-client can't store the server's pack, so the next start reads it again.")
	candidate.pack = newer


## Lets everybody go by a pack that is all here.
func use(candidate: Candidate) -> void:
	used_hash = candidate.pack_hash()
	_is_stored = candidate.is_stored
	pack.replace_with(candidate.pack)


func _catch_up_once(waiting: Stopwatch) -> Candidate:
	var candidate := await ask(waiting)
	if not candidate.result.ok:
		return candidate
	if _is_stored and candidate.pack_hash() == used_hash:
		# Also drops what an earlier try has left behind.
		_store.keep_manifest(candidate.manifest)
		return candidate

	await fetch(candidate, waiting)
	if candidate.pack:
		hash_before = used_hash
		use(candidate)
	return candidate


func _read(path: String, waiting: Stopwatch) -> Answer:
	var seconds := Courier.PATIENCE_SECONDS
	if waiting:
		seconds = PATIENCE_SECONDS - waiting.seconds()
		if seconds <= 0.0:
			return Answer.none()

	var request := Request.read(path)
	request.is_about_pack = true
	return await _courier.deliver(request, seconds)
