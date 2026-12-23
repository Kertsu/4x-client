extends RefCounted
## When a player can found an alliance, as the engine's `createAlliance` decides it.

const JoiningRules := preload("joining_rules.gd")
const Pack := preload("../pack/pack.gd")
const RenameRules := preload("../rename/rename_rules.gd")

## For a player who doesn't have to wait.
const NO_WAIT_MS := 0

## The longest name or tag the server looks at, in characters.
const LONGEST_TEXT := 64

## Letters and digits of every script. `\p{Cn}` is what Godot has never heard of, as in
## `rename_rules.gd`. A `$` would let a line break at the end through.
const TAG_CHARACTERS := "^[\\p{L}\\p{Nd}\\p{Cn}]*\\z"


## Everything that is missing. The first entry has the code the server would refuse it with. `tag`
## is empty for none, and until `wait_ends_ms` the player can't be in another alliance. Whether a
## name or a tag is banned or taken, only the server knows.
static func missing(
	pack: Pack, is_member: bool, wait_ends_ms: int, name: String, tag: String, now_ms: int
) -> Array[FourXMissing]:
	var entries: Array[FourXMissing] = []
	if not name:
		entries.append(FourXMissing.new("BAD_REQUEST", name, 0, LONGEST_TEXT))
	for text: String in [name, tag]:
		if text.length() > LONGEST_TEXT:
			entries.append(FourXMissing.new("BAD_REQUEST", text, text.length(), LONGEST_TEXT))

	entries.append_array(JoiningRules.missing(is_member, wait_ends_ms, now_ms))
	if not RenameRules.trimmed(name):
		entries.append(FourXMissing.new("INVALID_NAME", "", 0, 1))
	entries.append_array(_faults_of_tag(pack, tag))
	return entries


static func _faults_of_tag(pack: Pack, tag: String) -> Array[FourXMissing]:
	var faults: Array[FourXMissing] = []
	var length := tag.length()
	if length < pack.alliance.shortest_tag:
		faults.append(FourXMissing.new("INVALID_TAG", tag, length, pack.alliance.shortest_tag))
	if length > pack.alliance.longest_tag:
		faults.append(FourXMissing.new("INVALID_TAG", tag, length, pack.alliance.longest_tag))
	if not RegEx.create_from_string(TAG_CHARACTERS).search(tag):
		faults.append(FourXMissing.new("INVALID_TAG", tag))
	return faults
