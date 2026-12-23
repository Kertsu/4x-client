extends RefCounted
## What the player's ranks and titles pay. It has nothing to do with the alliance that the player is
## in now: what was earned stays when they leave.

const KeptAnswer := preload("../part/kept_answer.gd")
const PartKeeper := preload("../part/part_keeper.gd")
const RewardList := preload("reward_list.gd")

const PATH := "alliance/rewards"

var _keeper: PartKeeper
## Null until somebody asks for it, so that a game without such rewards reads nothing.
var _list: KeptAnswer
## How many claims are under way. The list is read again after each of them.
var _claims := 0


func _init(keeper: PartKeeper) -> void:
	_keeper = keeper


## Whether the server has told. If not, or if that may be old, it is read.
func is_known() -> bool:
	_open()
	return _list.ask() != null


## All that can be claimed now, as far as the client knows. What may be old is read.
func ask() -> Array[FourXAllianceReward]:
	var copies: Array[FourXAllianceReward] = []
	if is_known():
		var list: RewardList = _list.find_state()
		for payout: FourXAllianceReward in list.rewards_at(_keeper.now_ms()):
			copies.append(payout.copy())
	return copies


func claim() -> FourXClaim:
	_open()
	_claims += 1
	_list.follows_orders = true
	var claimed := await _keeper.claim(PATH + "/claim", {"all": true})
	_claims -= 1
	_list.follows_orders = _claims > 0
	return claimed


## Begins to keep the list. No order changes it but a claim.
func _open() -> void:
	if not _list:
		_list = _keeper.keep(PATH, RewardList.of)
		_list.follows_orders = false
