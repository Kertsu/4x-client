@abstract
extends RefCounted
## Where a content pack comes from.

const PackStore := preload("pack_store.gd")

## The pack's entries of one kind, such as `buildings`, as parsed JSON. Null when the pack has none.
## What can't be read is added to `problems`.
@abstract func read_kind(kind: String, problems: Array[String]) -> Variant


## Where the pack of the server at `address` is kept, for a game that plays by that one. Null for a
## game that plays by this pack alone. Then the server isn't asked for its own.
func find_store(_address: String) -> PackStore:
	return null


## Every file of the pack by its path in it, such as `buildings/hall.json`, for the fake server to
## hand out.
func read_files() -> Dictionary[String, PackedByteArray]:
	return {}
