extends "../part/part_state.gd"
## The player's account as one answer of the server describes it. Only the player's own orders
## change it, or something that ends the session too.

const AccountStatus := preload("account_status.gd")
const JsonRecord := preload("../shared/json_record.gd")

var id := ""
## When the account may be deleted, or `NEVER_MS` while nobody has asked for it.
var deletes_ms := NEVER_MS


static func of(answer: JsonRecord, _at_ms: int) -> AccountStatus:
	var status := AccountStatus.new()
	status.id = answer.text("id")
	if answer.has("deletesAt"):
		status.deletes_ms = answer.moment_ms("deletesAt")
	return status
