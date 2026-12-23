extends RefCounted
## The hostile armies on the map of the fake server, and who has reached them. They belong to the
## world and not to a player: whoever arrives first fights first, whoever looks first.

const FakeMarch := preload("fake_march.gd")
const Fight := preload("fight.gd")
const Pack := preload("../pack/pack.gd")

const MS_PER_SECOND := 1000

var _pack: Pack
## The marches of all players that haven't arrived yet.
var _expected: Array[FakeMarch] = []
## Those that have, by their id, with what they met there.
var _arrived: Dictionary[String, FakeMarch] = {}
## When the beaten armies are back, by the id of their spawn.
var _back_ms: Dictionary[String, int] = {}


func _init(pack: Pack) -> void:
	_pack = pack


func expect(march: FakeMarch) -> void:
	_expected.append(march.copy())


## For a march that turned around before it arrived.
func forget(march_id: String) -> void:
	_expected = _expected.filter(func(march: FakeMarch) -> bool: return march.id != march_id)


## Lets everybody arrive who is there by `now_ms`, in the order of their time. At the same moment it
## goes by their ids.
func settle_to(now_ms: int) -> void:
	var due := _expected.filter(func(march: FakeMarch) -> bool: return march.arrives_ms <= now_ms)
	due.sort_custom(
		func(left: FakeMarch, right: FakeMarch) -> bool:
			if left.arrives_ms == right.arrives_ms:
				return left.id < right.id
			return left.arrives_ms < right.arrives_ms
	)
	for march: FakeMarch in due:
		_expected.erase(march)
		_arrive(march)


## Tells a march of a base what it met. It has to have arrived.
func tell(march: FakeMarch) -> void:
	march.outcome = _arrived[march.id].outcome
	march.fight = _arrived[march.id].fight


func beat(spawn_id: String, back_ms: int) -> void:
	_back_ms[spawn_id] = back_ms


## When the army is back that was there last. In the past for one that is there.
func back_ms_of(spawn_id: String) -> int:
	return _back_ms.get(spawn_id, 0)


func _arrive(march: FakeMarch) -> void:
	_arrived[march.id] = march
	if march.arrives_ms < back_ms_of(march.spawn.id):
		march.outcome = FakeMarch.NO_TARGET
		return

	march.outcome = FakeMarch.FOUGHT
	var hostile := _pack.find_army_at(march.spawn.id)
	march.fight = Fight.between(_pack, march.army, hostile.army, march.modifiers)
	if march.has_won():
		beat(march.spawn.id, march.arrives_ms + march.spawn.respawn_seconds * MS_PER_SECOND)
