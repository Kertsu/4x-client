extends RefCounted
## How this screen says things. The add-on has no text for players: it gives numbers and codes, and
## every game finds its own words, icons and languages for them.

const BonusWording := preload("bonus_wording.gd")

const SECONDS_PER_MINUTE := 60
const MINUTES_PER_HOUR := 60

const TOO_OLD := "This version is too old. Get the new one in the store. Your base waits for you."

const CHATS: Dictionary[String, String] = {FourXChat.WORLD: "World", FourXChat.ALLIANCE: "Alliance"}


static func resource(client: FourXClient, resource_id: String) -> String:
	var amount := client.amount_of(resource_id)
	var storage := client.storage_of(resource_id)
	var limit := "" if is_inf(storage) else " / %d" % storage
	var full := ", full" if amount >= storage else ""

	return (
		"%s: %d%s, %+d per hour%s" % [resource_id, amount, limit, client.rate_of(resource_id), full]
	)


static func unit(client: FourXClient, unit_id: String) -> String:
	var text := "%s, %d at home" % [unit_id, client.units_of(unit_id)]
	var wounded := client.wounded_of(unit_id)
	return "%s, %d wounded" % [text, wounded] if wounded > 0 else text


static func hospital(client: FourXClient) -> String:
	var wounded := 0
	for unit_id: String in client.unit_ids():
		wounded += client.wounded_of(unit_id)
	var healing := client.healing()
	if client.hospital_capacity() == 0 and wounded == 0 and not healing:
		return "No hospital, so whoever falls is dead"

	var healed := ", %d being healed" % healing.count if healing else ""
	return "Hospital: %d wounded%s, holds %d" % [wounded, healed, client.hospital_capacity()]


static func all_running(client: FourXClient) -> String:
	var lines: PackedStringArray = []
	for build: FourXBuild in client.builds():
		lines.append("%s: %s" % [job(build), time(client.time_left(build))])
	for training: FourXTraining in client.trainings():
		lines.append("%s: %s" % [job(training), time(client.time_left(training))])
	var healing := client.healing()
	if healing:
		lines.append("%s: %s" % [job(healing), time(client.time_left(healing))])
	for research: FourXResearch in client.researches():
		lines.append("%s: %s" % [job(research), time(client.time_left(research))])

	for perk: FourXPerk in client.perks():
		lines.append("%s works for %s" % [perk.item_id, time(client.time_left(perk))])

	return "nothing" if lines.is_empty() else "\n".join(lines)


static func job(running: FourXJob) -> String:
	if running is FourXBuild:
		var build: FourXBuild = running
		return "%s to level %d" % [building(build.building_id, build.slot), build.level]
	if running is FourXResearch:
		var research: FourXResearch = running
		return "%s to level %d" % [research.research_id, research.level]

	if running is FourXHealing:
		var healing: FourXHealing = running
		return "healing %d × %s" % [healing.count, healing.unit_id]

	var training: FourXTraining = running
	return "%d × %s" % [training.count, training.unit_id]


## Slots count from 0 and players from 1: the second farm is "farm 2". The first is just "farm".
static func building(building_id: String, slot: int) -> String:
	return "%s %d" % [building_id, slot + 1] if slot > 0 else building_id


## What using `count` of an item does, and how much of that or of a running perk would be lost.
static func effect(client: FourXClient, item: FourXItem, count: int, target: FourXJob) -> String:
	if item.effect == FourXItem.SPEED_UP:
		var seconds := item.seconds * count
		var text := "Ends a job %s sooner" % time(seconds)
		var wasted := seconds - client.time_left(target) if target else 0.0
		return "%s, %s too much" % [text, time(wasted)] if wasted > 0 else text

	if item.effect == FourXItem.PERK:
		var perk := client.perk_replaced_by(item.id)
		var end := ""
		if perk:
			end = ", and ends %s with %s left" % [perk.item_id, time(client.time_left(perk))]
		return "Gives %s for %s%s" % [BonusWording.given(item), time(item.seconds), end]

	if item.effect == FourXItem.VIP_POINTS:
		return "Gives %d VIP points" % (item.vip_points * count)

	if item.effect == FourXItem.DROP:
		return "Gives one of these by chance:\n%s" % chances(client.drops, item.id)

	return "Gives %s" % "; ".join(_gains(client, item.resources, count))


static func end_of_session(reason: String) -> String:
	match reason:
		"signed-in-elsewhere", "session-cap":
			return "You went on playing on another phone. Try again to play here."
		"ACCOUNT_BANNED":
			return "You can't play here any more."
		"deletion":
			return "Your account will be deleted in some days. Sign in before that to keep it."
		FourXResult.ACCOUNT_DELETED:
			return "Your account was deleted."
		_:
			return "You were signed out: %s" % reason


static func account(content: FourXAccount) -> String:
	if not content.is_known():
		return "Asking the server…"
	if not content.is_to_be_deleted():
		return "Your id: %s" % content.id()

	var left := time(content.time_until_deletion())
	return "Your id: %s. Your account will be deleted in %s" % [content.id(), left]


static func cost(price: FourXCost) -> String:
	var parts: PackedStringArray = []
	for resource_id: String in price.resources:
		parts.append("%d %s" % [price.resources[resource_id], resource_id])
	for item_id: String in price.items:
		parts.append("%d × %s" % [price.items[item_id], item_id])
	if price.seconds > 0:
		parts.append(time(price.seconds))

	return "Costs %s" % ", ".join(parts)


static func reward(content: FourXReward, vip_points: int = 0) -> String:
	var parts: PackedStringArray = []
	for resource_id: String in content.resources:
		parts.append("%d %s" % [content.resources[resource_id], resource_id])
	for item_id: String in content.items:
		parts.append("%d × %s" % [content.items[item_id], item_id])
	if vip_points > 0:
		parts.append("%d VIP points" % vip_points)

	return "nothing" if parts.is_empty() else ", ".join(parts)


## The chances as the server gives them, and beside them when something good comes for sure.
static func chances(part: FourXDrops, item_id: String) -> String:
	var refusal := part.refusal_of(item_id)
	if refusal:
		return "The server doesn't tell the chances: %s" % refusal

	var parts: PackedStringArray = []
	var guaranteed: PackedStringArray = []
	for chance: FourXChance in part.chances_of(item_id):
		parts.append("%s %% %s: %s" % [chance.percent, chance.entry_id, reward(chance.reward)])
		if chance.is_guaranteed:
			guaranteed.append(chance.entry_id)
	if parts.is_empty():
		return "Asking the server…"

	var text := "\n".join(parts)
	var within := part.guaranteed_in(item_id)
	if within > 0:
		text += "\nFor sure within %d more: %s" % [within, " or ".join(guaranteed)]
	elif not guaranteed.is_empty():
		text += "\nFor sure after some more: %s" % " or ".join(guaranteed)
	return text


## A game has words and a show for each entry of its tables. This screen makes do with the ids.
static func opening(content: FourXOpening) -> String:
	var parts: PackedStringArray = []
	for entry_id: String in content.entries:
		parts.append("%d × %s" % [content.entries[entry_id], entry_id])
	var text := "It was %s. You got %s" % [", ".join(parts), reward(content.reward)]
	for resource_id: String in content.debt_paid:
		text += ", and %d %s paid your debt" % [content.debt_paid[resource_id], resource_id]

	return text + "."


static func daily_reward(part: FourXDailyReward) -> String:
	return reward(part.next_reward(), part.next_vip_points())


static func vip_level(part: FourXVip) -> String:
	if not part.is_known():
		return "Asking the server…"
	if part.level() == part.last_level():
		return "Level %d, the last one: %d points" % [part.level(), part.points()]

	return (
		"Level %d: %d of %d points for the next one"
		% [part.level(), part.points(), part.points_for(part.level() + 1)]
	)


static func vip_reward(part: FourXVip) -> String:
	var daily := part.daily_reward()
	if not daily:
		return "Nothing every day" if part.is_known() else ""

	return ("Waiting: %s" if part.is_waiting() else "Tomorrow: %s") % reward(daily)


## A game has a name for each of its quests. This screen makes do with the id.
static func quest(content: FourXQuest, time_left: float) -> String:
	var parts: PackedStringArray = [content.id]
	if not is_inf(time_left):
		parts.append("starts over in %s" % time(time_left))
	if content.is_locked:
		parts.append("locked")
	if content.waits_for:
		parts.append("first claim everything of %s" % content.waits_for)
	if not content.missing.is_empty():
		parts.append(missing(content.missing))

	return ", ".join(parts)


static func quest_step(step: FourXQuestStep) -> String:
	var text := "%d of %d for %s" % [step.progress, step.goal, reward(step.reward)]
	if step.is_claimed:
		return text + ", claimed"
	if not step.missing.is_empty():
		return "%s. %s" % [text, missing(step.missing)]

	return text


static func all_events(client: FourXClient) -> String:
	if not client.events.is_known():
		return "Asking the server…"

	var lines: PackedStringArray = []
	for content: FourXEvent in client.events.all():
		lines.append(event(content, client.events.time_left(content)))
		for tier: FourXEventTier in content.tiers:
			var reached := ", reached" if tier.is_reached else ""
			if tier.is_claimed:
				reached = ", claimed"
			lines.append("    %d points for %s%s" % [tier.points, reward(tier.reward), reached])

	return "none" if lines.is_empty() else "\n".join(lines)


## A game has a name for each of its events, by the template, and says how to score in it.
static func event(content: FourXEvent, time_left: float) -> String:
	var ends := {
		FourXEvent.UPCOMING: "begins in %s",
		FourXEvent.ACTIVE: "ends in %s",
		FourXEvent.ENDED: "over, pays in %s",
	}
	var countdown: String = ends[content.state] % time(time_left)
	var text := "%s, %s: %d points" % [content.template_id, countdown, content.points]
	return text if content.missing.is_empty() else "%s. %s" % [text, missing(content.missing)]


static func event_claim(content: FourXEvent, tier: FourXEventTier, time_left: float) -> String:
	return "Claim %s of %s, %s left" % [reward(tier.reward), content.template_id, time(time_left)]


static func ranking_title(client: FourXClient, content: FourXEvent) -> String:
	var is_final := client.events.is_ranking_final(content)
	return "Ranking of %s%s" % [content.template_id, ", final" if is_final else ""]


static func ranking(client: FourXClient, content: FourXEvent) -> String:
	if not client.events.is_ranking_known(content):
		return "Asking the server…"

	var lines: PackedStringArray = []
	var is_player_in_it := false
	for entry: FourXRankingEntry in client.events.ranking(content):
		lines.append(place(entry))
		is_player_in_it = is_player_in_it or entry.is_own
	var own := client.events.own_place(content)
	if own and not is_player_in_it:
		lines.append("…\n%s" % place(own))

	return "Nobody has points" if lines.is_empty() else "\n".join(lines)


## The name comes a moment after the place.
static func place(entry: FourXRankingEntry) -> String:
	var tag := "[%s] " % entry.alliance_tag if entry.alliance_tag else ""
	var player := tag + entry.name if entry.name else "…"
	var you := " (you)" if entry.is_own else ""
	return "%d. %s%s: %d points" % [entry.rank, player, you, entry.points]


## What a prize is for, and what the player should know before they claim it.
static func prize(content: FourXPrize, time_left: float) -> String:
	var parts: PackedStringArray = ["%s: %s" % [_reason_of(content), reward(content.reward)]]
	for resource_id: String in content.overflow:
		parts.append("no room for %d %s" % [content.overflow[resource_id], resource_id])
	if not is_inf(time_left):
		parts.append("%s left" % time(time_left))

	return ", ".join(parts)


## The payload has what a report is about, by the engine's names. The date is in UTC.
static func report(content: FourXReport) -> String:
	var date := Time.get_datetime_string_from_unix_time(content.happened_ms / 1000, true)
	var gains := reward(content.reward)
	match content.kind:
		FourXReport.PURCHASE:
			return "%s  Bought %s and got %s" % [date, content.payload.get("offerId"), gains]
		FourXReport.QUEST:
			return "%s  Not claimed in %s: %s" % [date, content.payload.get("questId"), gains]
		FourXReport.EVENT:
			return "%s  Not claimed in %s: %s" % [date, content.payload.get("templateId"), gains]
		FourXReport.DAILY_REWARD:
			return "%s  Daily reward, day %d" % [date, content.payload.get("streak", 0)]
		FourXReport.VIP_LEVEL:
			return "%s  VIP level %d" % [date, content.payload.get("level", 0)]
		FourXReport.VIP_DAILY_REWARD:
			return "%s  Got %s for VIP level %d" % [date, gains, content.payload.get("level", 0)]
		_:
			# The server is newer than this screen.
			return "%s  %s" % [date, content.kind]


static func offer_title(client: FourXClient, content: FourXOffer) -> String:
	var parts: PackedStringArray = [content.id]
	if content.limit != FourXOffer.UNLIMITED:
		parts.append("%d of %d left" % [content.remaining, content.limit])
	if content.reset != FourXOffer.NEVER:
		parts.append("starts over in %s" % time(client.store.time_until(content.resets_ms)))
	if client.store.time_until(content.begins_ms) > 0:
		parts.append("begins in %s" % time(client.store.time_until(content.begins_ms)))
	elif not content.is_on_sale:
		parts.append("over")
	elif not is_inf(client.store.time_until(content.ends_ms)):
		parts.append("ends in %s" % time(client.store.time_until(content.ends_ms)))

	return ", ".join(parts)


## What an offer gives, and how much of that would be lost.
static func offer_reward(client: FourXClient, content: FourXOffer) -> String:
	var parts := _gains(client, content.reward.resources, 1)
	for item_id: String in content.reward.items:
		parts.append("%d × %s" % [content.reward.items[item_id], item_id])

	return "Gives %s" % "; ".join(parts)


static func chat(client: FourXClient, kind: String) -> String:
	var title := CHATS[kind]
	if not client.chat.is_known(kind):
		return "%s: asking the server…" % title
	var missing_for_any := client.chat.missing_for_posting(kind, "a")
	if missing_for_any.any(
		func(entry: FourXMissing) -> bool: return entry.reason == "NOT_IN_ALLIANCE"
	):
		return "%s: you are in none" % title
	return "%s: nobody has written yet" % title if client.chat.messages(kind).is_empty() else title


static func chat_author(message: FourXChatMessage) -> String:
	var tag := "[%s] " % message.author_tag if message.author_tag else ""
	var you := " (you)" if message.is_own else ""
	return "%s%s%s" % [tag, message.author_name, you]


static func missing(entries: Array[FourXMissing]) -> String:
	var parts: PackedStringArray = []
	for entry: FourXMissing in entries:
		match entry.reason:
			"INSUFFICIENT_RESOURCES", "INSUFFICIENT_ITEMS":
				parts.append("%d more %s" % [entry.needed - entry.available, entry.id])
			"PREREQUISITE_NOT_MET":
				parts.append(_requirement(entry))
			"OFFER_LOCKED", "CHAT_REQUIREMENTS_NOT_MET":
				var vip := "VIP level %d" % entry.needed
				parts.append(vip if entry.any_of.is_empty() else _requirement(entry))
			"OFFER_UNAVAILABLE":
				parts.append("it isn't on sale")
			"PURCHASE_LIMIT_REACHED":
				parts.append("sold out")
			"TRAINING_CAPACITY_EXCEEDED":
				parts.append("at most %d at once" % entry.available)
			"BAD_REQUEST":
				parts.append("1 to %d at once" % entry.available)
			"RETIRED":
				parts.append("nobody gets this any more")
			"MAX_LEVEL_REACHED":
				parts.append("nothing above this level")
			"ALREADY_QUEUED":
				parts.append("already under way")
			"INSUFFICIENT_WOUNDED":
				parts.append("only %d wounded" % entry.available)
			"QUEUE_BUSY", "TRAINING_BUSY", "RESEARCH_BUSY", "HEAL_BUSY":
				parts.append("a free queue")
			"TRAINING_BUILDING_NOT_BUILT":
				parts.append("a %s" % entry.id)
			"INVALID_TARGET":
				parts.append("a job to speed up")
			"CHAT_TEXT_TOO_LONG":
				parts.append("%d characters fewer" % (entry.needed - entry.available))
			"CHAT_RATE_LIMITED":
				parts.append("%d seconds of patience" % entry.needed)
			"NOT_IN_ALLIANCE":
				parts.append("an alliance")
			"ROLE_ALREADY_CHOSEN":
				parts.append("you have a role, and it is for good")
			_:
				parts.append(entry.reason)

	return "Nothing missing" if parts.is_empty() else "Missing: %s" % ", ".join(parts)


static func time(seconds: float) -> String:
	var whole := ceili(seconds)
	var minutes := whole / SECONDS_PER_MINUTE
	if minutes < MINUTES_PER_HOUR:
		return "%d:%02d" % [minutes, whole % SECONDS_PER_MINUTE]

	return (
		"%d:%02d:%02d"
		% [minutes / MINUTES_PER_HOUR, minutes % MINUTES_PER_HOUR, whole % SECONDS_PER_MINUTE]
	)


static func _reason_of(content: FourXPrize) -> String:
	if content.kind != FourXPrize.EVENT_PLACE:
		# The server is newer than this screen.
		return content.kind

	var event_id: String = content.details.get("templateId", "an event")
	var places: PackedStringArray = []
	if content.details.get("rank") != null:
		places.append("Place %d" % content.details.rank)
	if content.details.get("allianceRank") != null:
		places.append("Place %d of your alliance" % content.details.allianceRank)
	return "%s in %s" % [" and ".join(places), event_id]


## Amounts of resources, and what of each the stores have no room for.
static func _gains(client: FourXClient, amounts: Dictionary, count: int) -> PackedStringArray:
	var parts: PackedStringArray = []
	for resource_id: String in amounts:
		var each: float = amounts[resource_id]
		var amount := each * count
		var room := maxf(0.0, client.storage_of(resource_id) - client.amount_of(resource_id))
		var lost := ", no room for %d" % ceili(amount - room) if amount > room else ""
		parts.append("%d %s%s" % [amount, resource_id, lost])
	return parts


static func _requirement(entry: FourXMissing) -> String:
	var options: PackedStringArray = []
	for option: FourXLevelRequirement in entry.any_of:
		var number := "%d × " % option.count if option.count > 1 else ""
		options.append("%s%s level %d" % [number, option.id, option.level])

	return " or ".join(options)
