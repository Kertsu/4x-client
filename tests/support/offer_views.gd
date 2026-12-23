extends RefCounted
## Offers as the engine describes them.


## One for 5 gems that is always on sale, with `changes`.
static func offer(id: String, changes: Dictionary = {}) -> Dictionary:
	var plain := {
		"id": id,
		"currency": "gems",
		"price": 5,
		"reward": {"resources": {}, "items": {"key": 1}},
		"limit": null,
		"limitResets": null,
		"limitResetsAt": null,
		"purchased": 0,
		"remaining": null,
		"requires": null,
		"locked": false,
		"availableFrom": null,
		"availableUntil": null,
		"available": true,
	}
	return plain.merged(changes, true)


static func resets(kind: String, moment: String) -> Dictionary:
	return {"limitResets": kind, "limitResetsAt": moment}
