extends RefCounted
## What the leader of an alliance can do with it, as the engine decides it.

## The longest description the server takes. It is the engine's own limit, so no pack has it.
const LONGEST_DESCRIPTION := 500

const BYTES_PER_CHARACTER := 2


## Everything that keeps the player from describing their alliance like this. The first entry has
## the code the server would refuse it with. No rank may do it, only the leader.
static func missing_for_describing(is_leader: bool, description: String) -> Array[FourXMissing]:
	var entries: Array[FourXMissing] = []
	if not is_leader:
		entries.append(FourXMissing.new("NOT_PERMITTED"))
	var length := _length_of(description)
	if length > LONGEST_DESCRIPTION:
		entries.append(FourXMissing.new("DESCRIPTION_TOO_LONG", "", length, LONGEST_DESCRIPTION))
	return entries


## As JavaScript counts: an emoji and some rare letters are two characters.
static func _length_of(text: String) -> int:
	@warning_ignore("integer_division")
	return text.to_utf16_buffer().size() / BYTES_PER_CHARACTER
