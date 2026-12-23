extends VBoxContainer
## What the ranks and titles of one player have paid, and claiming it. It is there for a player in
## no alliance too, because what was earned stays.

var _alliance: FourXAlliances

var _waiting := _new_label()
var _claim := Button.new()
## What the last claim brought.
var _got := _new_label()


## `order` gives an order for a button, as in `alliance_box.gd`.
func _init(alliance: FourXAlliances, order: Callable) -> void:
	_alliance = alliance

	add_child(_waiting)
	_claim.text = "Claim it all"
	_claim.pressed.connect(order.bind(_claim, _claim_all))
	add_child(_claim)
	add_child(_got)


## Asks the client again and shows the answers.
func redraw() -> void:
	var lines: PackedStringArray = []
	for payout: FourXAllianceReward in _alliance.rewards():
		var seconds := ceili(_alliance.time_to_claim(payout))
		var seat := payout.rank_id if payout.rank_id else payout.title_id
		lines.append("%s for %s, for %d seconds" % [list(payout.reward), seat, seconds])
	_waiting.text = "To claim:\n%s" % "\n".join(lines)
	for control: Control in [_waiting, _claim]:
		control.visible = not lines.is_empty()
	_got.visible = _got.text != ""


## Such as "5 gems".
static func list(reward: FourXReward) -> String:
	var parts: PackedStringArray = []
	for amounts: Dictionary[String, int] in [reward.resources, reward.items]:
		for id: String in amounts:
			parts.append("%d %s" % [amounts[id], id])
	return ", ".join(parts) if not parts.is_empty() else "nothing"


func _claim_all() -> FourXResult:
	var claim := await _alliance.claim_rewards()
	if claim.ok:
		_got.text = "Claimed %s" % list(claim.reward)
	return claim


func _new_label() -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
