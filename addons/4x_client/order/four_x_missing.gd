class_name FourXMissing
extends RefCounted
## One thing that stands in the way of an order.
##
## [member reason] is the engine's code, the same the server would refuse the order with. What the
## other fields hold depends on it:
## [br]- [code]INSUFFICIENT_RESOURCES[/code], [code]INSUFFICIENT_ITEMS[/code]: [member id] is the
## resource or item, [member needed] what the order costs and [member available] what the base has.
## [br]- [code]PREREQUISITE_NOT_MET[/code]: one of [member any_of] is enough.
## [br]- [code]OFFER_LOCKED[/code]: one of [member any_of] is enough. When that is empty, the offer
## asks for the VIP level [member needed].
## [br]- [code]OFFER_UNAVAILABLE[/code], [code]PURCHASE_LIMIT_REACHED[/code],
## [code]UNKNOWN_OFFER[/code]: [member id] is the offer.
## [br]- [code]TRAINING_CAPACITY_EXCEEDED[/code]: [member id] is the building, [member needed] the
## units asked for and [member available] the most that all of them train in one order together.
## [br]- [code]BAD_REQUEST[/code]: [member id] is the unit or item, [member needed] how many were
## asked for and [member available] the most the server takes in one order. It takes no fewer
## than 1. For a slot below 0, [member id] is the building and [member needed] the slot. For an
## alliance, [member id] is the name or the tag, and [member needed] how many characters it has.
## [br]- [code]INVALID_COUNT[/code]: [member id] is the item, [member needed] how many were asked
## for and [member available] is 1, because a perk, or what unlocks something, is used one at a
## time. For a march or a formation, [member id] is the unit of which fewer than 1 should go, or
## empty when nobody is in the army of a march.
## [br]- [code]UNKNOWN_SLOT[/code]: [member id] is the building, [member needed] the slot asked for
## and [member available] how many the pack has. The first one is 0.
## [br]- [code]QUEUE_BUSY[/code], [code]TRAINING_BUSY[/code], [code]RESEARCH_BUSY[/code]:
## [member needed] is the jobs that are running and [member available] how many may run at once. For
## training, [member id] is the building.
## [br]- [code]HEAL_BUSY[/code]: units are being healed. The numbers are like those above.
## [br]- [code]INSUFFICIENT_WOUNDED[/code]: [member id] is the unit, [member needed] how many were
## asked for and [member available] how many are wounded, without those that are being healed.
## [br]- [code]ALREADY_QUEUED[/code], [code]MAX_LEVEL_REACHED[/code],
## [code]TRAINING_BUILDING_NOT_BUILT[/code], [code]UNKNOWN_BUILDING[/code],
## [code]UNKNOWN_UNIT[/code], [code]UNKNOWN_RESEARCH[/code]: [member id] is the building, unit or
## research.
## [br]- [code]RETIRED[/code]: the content pack has taken it out. [member id] is the building, unit,
## research or role.
## [br]- [code]INVALID_TARGET[/code], [code]UNKNOWN_ITEM[/code], [code]ALREADY_UNLOCKED[/code],
## [constant FourXResult.ITEM_NOT_SUPPORTED]: [member id] is the item.
## [br]- [code]INSUFFICIENT_UNITS[/code]: [member id] is the unit, [member needed] how many should
## go and [member available] how many are at home.
## [br]- [code]MARCH_LIMIT_REACHED[/code]: [member needed] is the marches that are out and
## [member available] how many may be out at once.
## [br]- [code]MARCH_SIZE_EXCEEDED[/code]: [member needed] is all units of the army and
## [member available] the most that one march may have.
## [br]- [code]UNIT_CANNOT_FIGHT[/code]: [member id] is the unit.
## [br]- [code]UNKNOWN_SPAWN[/code], [code]RALLY_REQUIRED[/code]: [member id] is the place of the
## hostile army.
## [br]- [code]UNKNOWN_FORMATION[/code]: [member needed] is the formation asked for and
## [member available] how many the base has. The first one is 0.
## [br]- [code]UNKNOWN_ROLE[/code], [code]ROLE_ALREADY_CHOSEN[/code]: [member id] is the role asked
## for.
## [br]- [code]RENAME_NOT_ALLOWED[/code]: nothing the base has gives the right to another name.
## [br]- [code]INVALID_NAME[/code]: [member id] is the name without the spaces at its ends. When it
## is too short or too long, [member needed] is how many characters it has, and [member available]
## the fewest or the most a name can have. Both are 0 when it has a character that no name can have.
## The name of an alliance only needs 1.
## [br]- [code]RENAME_COOLDOWN[/code]: [member needed] is how many seconds the player still has to
## wait for another name.
## [br]- [code]ALREADY_IN_ALLIANCE[/code]: the player has to leave their alliance first.
## [br]- [code]ALLIANCE_COOLDOWN[/code]: [member needed] is how many seconds the player still has to
## wait for another alliance.
## [br]- [code]NOT_IN_ALLIANCE[/code]: the player is in none.
## [br]- [code]ALLIANCE_FULL[/code]: [member needed] is how many members the alliance has and
## [member available] the most it can have.
## [br]- [code]NOT_PERMITTED[/code]: the player may not do this in the alliance, or not with this
## member. Some of it only the leader can do, and some a member of the right rank.
## [br]- [code]UNKNOWN_MEMBER[/code]: [member id] is the base. It is of no other member of the
## alliance.
## [br]- [code]UNKNOWN_RANK[/code], [code]UNKNOWN_TITLE[/code]: [member id] is the rank or the
## title.
## [br]- [code]RANK_FULL[/code], [code]TITLE_FULL[/code]: [member id] is the rank or the title,
## [member needed] how many members have it and [member available] the most that can.
## [br]- [code]RANK_TOO_LOW[/code]: [member id] is the lowest rank that the title needs.
## [br]- [code]DESCRIPTION_TOO_LONG[/code]: [member needed] is how many characters the description
## has and [member available] the most it can have. Most emojis count as two or more.
## [br]- [code]INVALID_ANNOUNCEMENT_TEXT[/code]: the text has nothing but spaces.
## [br]- [code]ANNOUNCEMENT_TOO_LONG[/code]: [member needed] is how many characters the text has and
## [member available] the most it can have. Most emojis count as one here.
## [br]- [code]ANNOUNCEMENT_RATE_LIMITED[/code]: [member needed] is how many seconds the alliance
## still has to wait until somebody can write to all its members again.
## [br]- [code]NOT_ENABLED[/code]: the game has no such chat.
## [br]- [code]INVALID_CHAT_TEXT[/code]: the text has nothing that shows.
## [br]- [code]CHAT_TEXT_TOO_LONG[/code]: the numbers are like those of
## [code]ANNOUNCEMENT_TOO_LONG[/code].
## [br]- [code]CHAT_REQUIREMENTS_NOT_MET[/code]: like [code]OFFER_LOCKED[/code], for writing in a
## chat.
## [br]- [code]CHAT_RATE_LIMITED[/code]: [member needed] is how many seconds the player still has to
## wait until they can write there again.
## [br]- [code]ALLIANCE_BUILD_HELP_DISABLED[/code]: the game has no build help.
## [br]- [code]UNKNOWN_ACTIVE_UPGRADE[/code], [code]BUILD_HELP_ALREADY_REQUESTED[/code]:
## [member id] is the building. Its upgrade has ended, or the player has asked for help with it.
## [br]- [code]UNKNOWN_BUILD_HELP_REQUEST[/code]: the upgrade has ended, or its owner has left the
## alliance.
## [br]- [code]BUILD_HELP_SELF[/code]: the upgrade is the player's own.
## [br]- [code]BUILD_HELP_ALREADY_GIVEN[/code]: the player has helped with it.
## [br]- [code]BUILD_HELP_LIMIT_REACHED[/code]: [member needed] is how many have helped and
## [member available] how many can.
## [br]- [code]INVALID_TAG[/code]: [member id] is the tag. The numbers are like those of
## [code]INVALID_NAME[/code]. In a game without tags, [member available] is 0 and
## [member needed] isn't.

var reason: String
var id: String
var needed: int
var available: int
var any_of: Array[FourXLevelRequirement] = []


func _init(
	code: String, of_id: String = "", needed_count: int = 0, available_count: int = 0
) -> void:
	reason = code
	id = of_id
	needed = needed_count
	available = available_count
