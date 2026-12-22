@abstract
extends RefCounted
## Where a content pack comes from.

## The pack's entries of one kind, such as `buildings`, as parsed JSON. Null when the pack has none.
## What can't be read is added to `problems`.
@abstract func read_kind(kind: String, problems: Array[String]) -> Variant
