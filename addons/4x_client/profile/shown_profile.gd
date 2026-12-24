extends "../part/part_state.gd"
## What the player shows of themselves, as one answer of the server describes it.

const JsonRecord := preload("../shared/json_record.gd")
const ShownProfile := preload("shown_profile.gd")

var name := ""
var avatar := ""
## Empty for none.
var frame := ""
var motto := ""
var alliance_tag := ""


static func of(answer: JsonRecord, _at_ms: int) -> ShownProfile:
	var shown := ShownProfile.new()
	shown.name = answer.text("name")
	shown.avatar = answer.text("avatar")
	shown.frame = answer.text("frame", "")
	shown.motto = answer.text("motto", "")
	shown.alliance_tag = answer.text("allianceTag", "")
	return shown
