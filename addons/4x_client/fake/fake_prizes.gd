extends RefCounted
## What the bases of the fake server have won and collect themselves, by the engine's rules.

const Answer := preload("../connection/answer.gd")
const FakeBase := preload("fake_base.gd")
const FakeEvents := preload("fake_events.gd")
const FakeJoinRequests := preload("fake_join_requests.gd")
const FakePlayer := preload("fake_player.gd")
const IsoTime := preload("../shared/iso_time.gd")
const Request := preload("../connection/request.gd")
const Uuid := preload("../shared/uuid.gd")

const BAD_REQUEST := 400
const NOT_FOUND := 404
const CONFLICT := 409

const PAGE_SIZE := 50
const MS_PER_DAY := 24 * 3600 * 1000
const NEVER_MS := 9_223_372_036_854_775_807

## By the id of the base.
var _won: Dictionary[String, Array] = {}


class Prize:
	extends RefCounted
	var id := Uuid.random()
	var kind: String
	var details: Dictionary
	var reward := FourXReward.new()
	var won_ms: int
	var expires_ms := NEVER_MS
	var is_claimed := false

	func can_be_claimed(now_ms: int) -> bool:
		return not is_claimed and expires_ms > now_ms


func add(base_id: String, prize: Prize) -> void:
	_won[base_id] = _won.get(base_id, []) + [prize]


## Gives everybody what their place in the final ranking of `run` has won. The place of an alliance
## wins nothing here.
func award(run: FakeEvents.Run, now_ms: int) -> void:
	for place: Dictionary in run.ranking.final_places():
		var rank: int = place.rank
		var reward := run.ranked_by.reward_for(rank)
		if not reward:
			continue

		var prize := Prize.new()
		prize.kind = "event.ranked"
		var points: int = place.points
		prize.details = details_of(run.id, run.template.id, rank, points)
		prize.reward = reward
		prize.won_ms = now_ms
		if run.ranked_by.prize_days > 0:
			prize.expires_ms = now_ms + run.ranked_by.prize_days * MS_PER_DAY
		var base_id: String = place.id
		add(base_id, prize)


## What the engine writes about a place in an event.
static func details_of(event_id: String, template_id: String, rank: int, points: int) -> Dictionary:
	return {
		"eventId": event_id,
		"templateId": template_id,
		"rank": rank,
		"points": points,
		"allianceId": null,
		"allianceRank": null,
		"alliancePoints": 0,
	}


## How many `base_id` can claim.
func count(base_id: String, now_ms: int) -> int:
	return _claimable(base_id, now_ms).size()


## The engine's answer about the prizes of `settled`, which is the base as it is now, with the
## fields this client reads. It has the first page only, because the client reads no other.
func to_view(settled: FakeBase, now_ms: int) -> Dictionary:
	var found := _claimable(settled.id, now_ms)
	return {
		"prizes": found.slice(0, PAGE_SIZE).map(_prize_to_view.bind(settled, now_ms)),
		"unclaimed": found.size(),
	}


## Claims the prize that `request` names. Null when `settled` has its reward.
func claim(player: FakePlayer, settled: FakeBase, request: Request, now_ms: int) -> Answer:
	var prize_id := request.path.get_slice("/", 4).uri_decode()
	if not FakeJoinRequests.is_id(prize_id):
		return _refuse(BAD_REQUEST, "BAD_REQUEST")
	var prize := _find(settled.id, prize_id.to_lower())
	if prize and prize.is_claimed:
		return _refuse(CONFLICT, "PRIZE_ALREADY_CLAIMED")
	if not prize or not prize.can_be_claimed(now_ms):
		return _refuse(NOT_FOUND, "UNKNOWN_PRIZE")

	prize.is_claimed = true
	player.results[request.key] = _pay(settled, prize)
	return null


## The newest first, and those of one moment by their ids.
func _claimable(base_id: String, now_ms: int) -> Array:
	var won: Array = _won.get(base_id, [])
	var found := won.filter(func(prize: Prize) -> bool: return prize.can_be_claimed(now_ms))
	found.sort_custom(
		func(left: Prize, right: Prize) -> bool:
			return left.id > right.id if left.won_ms == right.won_ms else left.won_ms > right.won_ms
	)
	return found


func _find(base_id: String, prize_id: String) -> Prize:
	for prize: Prize in _won.get(base_id, []):
		if prize.id == prize_id:
			return prize

	return null


## What `base` got and what it had no room for. Nobody owes anything here.
func _pay(base: FakeBase, prize: Prize) -> Dictionary:
	var given := base.give(prize.reward)
	var lost := {}
	for resource_id: String in prize.reward.resources:
		var missed: float = prize.reward.resources[resource_id] - given.resources[resource_id]
		if missed > 0.0:
			lost[resource_id] = missed
	given["overflow"] = lost
	return given


func _prize_to_view(prize: Prize, settled: FakeBase, now_ms: int) -> Dictionary:
	var expires_at: Variant = null
	if prize.expires_ms != NEVER_MS:
		expires_at = IsoTime.from_unix_ms(prize.expires_ms)
	return {
		"id": prize.id,
		"kind": prize.kind,
		"details": prize.details,
		"reward": {"resources": prize.reward.resources, "items": prize.reward.items},
		"createdAt": IsoTime.from_unix_ms(prize.won_ms),
		"expiresAt": expires_at,
		# On a copy, because this only says what a claim would do.
		"preview": _pay(settled.settled_to(now_ms), prize),
	}


func _refuse(status: int, code: String) -> Answer:
	return Answer.of(status, JSON.stringify({"error": code, "message": "refused for a prize"}))
