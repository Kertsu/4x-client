extends GutTest
## Names and looks on the fake server, where the scenarios can't get.

const Fact := preload("res://addons/4x_client/fake/fact.gd")
const FakeBase := preload("res://addons/4x_client/fake/fake_base.gd")
const FakeEvents := preload("res://addons/4x_client/fake/fake_events.gd")
const FakeProfiles := preload("res://addons/4x_client/fake/fake_profiles.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

const NOW_MS := 1_800_000_000_000

var base: FakeBase
var profiles: FakeProfiles


## In place of the quests, to hear every fact.
class Listener:
	extends "res://addons/4x_client/fake/fake_quests.gd"
	var _heard: Array[Fact]

	func _init(heard: Array[Fact]) -> void:
		_heard = heard

	func count(_base: FakeBase, fact: Fact) -> void:
		_heard.append(fact)


func test_a_first_name_leaves_out_what_the_pack_bans() -> void:
	_play_with({"nameMaxLength": 16, "bannedNamePatterns": ["b?a9"]})
	assert_eq(_name_of("12a94567-0000"), "Base-12a")
	assert_eq(_name_of("12345678-0000"), "Base-12345678")
	_play_with({"nameMaxLength": 6})
	assert_eq(_name_of("12345678-0000"), "Base-1")


func test_a_name_is_taken_by_a_base_without_a_client() -> void:
	_play_with({})
	profiles.add("other", " Ada ")

	assert_eq(_rename("aDA"), "NAME_TAKEN")
	assert_eq(_rename("Ada2"), "")
	assert_eq(_rename("ada2"), "", "nobody else has it")


func test_nothing_changes_when_any_of_it_is_refused() -> void:
	_play_with({"mottoMaxLength": 5})
	var changes := {"motto": "Hi", "name": "Rex", "avatar": "nobody"}

	assert_eq(profiles.change(base, changes, NOW_MS), "UNKNOWN_COSMETIC")
	var view := profiles.to_view(base.id)
	assert_eq([view["motto"], view["avatar"]], [null, "a"])
	assert_string_starts_with(str(view["name"]), "Base-")


## JavaScript's `\d` is only 0 to 9, whatever the script of the name is.
func test_reads_most_patterns_like_the_engine() -> void:
	_play_with({"bannedNamePatterns": ["ÄÖ", "\\d{3}", "\\bevil\\b", "(?<!un)fair"]})
	for banned: String in ["xäöx", "a123", "so evil", "FAIR"]:
		assert_eq(_rename(banned), "NAME_NOT_ALLOWED", banned)
	for allowed: String in ["a12", "٣٤٥", "devil", "unfair"]:
		assert_eq(_rename(allowed), "", allowed)


func test_says_which_pattern_it_can_not_read() -> void:
	_play_with({"bannedNamePatterns": ["\\u{41}", "boo"]})
	assert_push_error("The fake server can't read the banned pattern \\u{41} and allows it.")
	assert_engine_error("PCRE2")

	assert_eq(_rename("AAA"), "")
	assert_eq(_rename("Boo"), "NAME_NOT_ALLOWED")


func test_notes_both_names() -> void:
	_play_with({})
	var facts: Array[Fact] = []
	base.quests = Listener.new(facts)
	_rename("Rex")
	_rename(" Max ")

	assert_eq(facts[1].kind, "base.renamed")
	assert_eq(facts[1].attributes, {"oldName": "Rex", "newName": "Max"})


func test_what_is_put_on_is_unlocked() -> void:
	_play_with({"avatars": [{"id": "a", "default": true}, {"id": "b"}], "frames": [{"id": "f"}]})
	assert_eq(profiles.unlocks_to_view(base.id), {"avatars": ["a"], "frames": []})
	profiles.dress(base.id, "b", "f", "", "")

	assert_eq(profiles.unlocks_to_view(base.id), {"avatars": ["a", "b"], "frames": ["f"]})


## A base that may rename for free, in a pack with this profile.
func _play_with(profile: Dictionary) -> void:
	var whole := profile.merged({"avatars": [{"id": "a", "default": true}]})
	var grants := {"grants": {"rename": 1}}
	var kinds := {"resources": [], "buildings": [], "base": grants, "profile": whole}
	var source := PackInMemory.new(kinds)
	var pack := Pack.new(source)
	assert_eq(pack.problems, [])
	profiles = FakeProfiles.new(pack)
	base = FakeBase.prepared(pack, FakeEvents.new(source, []))
	profiles.add(base.id)


func _rename(new_name: String) -> String:
	return profiles.change(base, {"name": new_name}, NOW_MS)


func _name_of(base_id: String) -> String:
	profiles.add(base_id)
	return profiles.to_view(base_id)["name"]
