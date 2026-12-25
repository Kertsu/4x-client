extends RefCounted
## Orders on the fake server that give a player what is waiting for them. Each is null when it was
## given, and the server's refusal when not.

const Answer := preload("../connection/answer.gd")
const FakeBase := preload("fake_base.gd")
const FakePlayer := preload("fake_player.gd")
const FakeStreak := preload("fake_streak.gd")
const FakeVip := preload("fake_vip.gd")
const Pack := preload("../pack/pack.gd")
const Request := preload("../connection/request.gd")

const BAD_REQUEST := 400
const NOT_FOUND := 404
const CONFLICT := 409


static func claim_daily_reward(
	pack: Pack, player: FakePlayer, base: FakeBase, key: String, now_ms: int
) -> Answer:
	var problem := FakeStreak.problem(pack, base, now_ms)
	if problem:
		var status := NOT_FOUND if problem == "SIGN_IN_DISABLED" else CONFLICT
		return _refuse(status, problem, "refused for the daily reward")

	player.results[key] = FakeStreak.claim(pack, base, now_ms)
	return null


static func claim_vip_reward(pack: Pack, base: FakeBase, now_ms: int) -> Answer:
	var problem := FakeVip.problem(pack, base, now_ms)
	if problem:
		var status := NOT_FOUND if problem == "NO_VIP_DAILY_REWARD" else CONFLICT
		return _refuse(status, problem, "refused for the VIP reward")

	FakeVip.claim(pack, base, now_ms)
	return null


## Claims the step of the quest that `request` names.
static func claim_quest(
	player: FakePlayer, base: FakeBase, request: Request, now_ms: int
) -> Answer:
	var quest_id := request.path.get_slice("/", 4).uri_decode()
	var step: int = request.body.step
	var problem := base.quests.problem(base, quest_id, step, now_ms)
	if problem:
		var statuses := {
			"BAD_REQUEST": BAD_REQUEST, "UNKNOWN_STEP": BAD_REQUEST, "UNKNOWN_QUEST": NOT_FOUND
		}
		var status: int = statuses.get(problem, CONFLICT)
		return _refuse(status, problem, "refused for step %d of %s" % [step, quest_id])

	player.results[request.key] = base.quests.claim(base, quest_id, step, now_ms)
	return null


static func _refuse(status: int, code: String, message: String) -> Answer:
	return Answer.of(status, JSON.stringify({"error": code, "message": message}))
