# Using the client in a game

`FourXClient` is the one class a game talks to. This page shows how its parts fit together. Every method, signal and reason is described in Godot's own help: press F1 and search for `FourXClient`.

[samples/base_screen](../samples/base_screen) is a whole screen made this way, [samples/map_screen](../samples/map_screen) a map to drag around, and [samples/profile_screen](../samples/profile_screen) two players who change their profiles, found alliances, join each other's, lead them, give out ranks and titles that pay, write to all members, and help each other to build.

## Set it up

Make the client an autoload, so that it lives as long as the game:

```gdscript
# client.gd, added as the autoload "Client"
extends FourXClient


func _init() -> void:
	super(FourXHttpConnection.new("https://play.example.com"), FourXServerPack.new("res://content"))
```

`res://content` is the content pack the server runs. The client needs it for costs and requirements. What only servers may have, [stays out of the exported game](installing.md#in-the-game). When the server gets a newer pack later, [the client takes that one](#the-servers-pack).

Sign in once when the game starts. A new player gets a new base, and a returning one gets theirs back:

```gdscript
func _ready() -> void:
	var result := await Client.sign_in()
	if result.ok:
		show_base()
	else:
		show_try_again(result.reason)
```

Every player is a guest: the phone makes a secret the first time, keeps it, and signs in with it from then on. Nobody has to type anything, and there is no other way back to the base. So `sign_out()`, which forgets the secret, is only for starting over.

Without a connection, let the player try again: call `sign_in()` again.

`SESSION_UNREADABLE`, `NOT_FOUND` and `ACCOUNT_DELETED` mean that the player from last time can't come back. The last one is what is left of [an account that was deleted](#deleting-the-account). The client never starts a new base in their place by itself. Ask the player, then call `sign_out()` and `sign_in()`.

## The server's pack

The costs, times and rewards of a game are in its pack. When you change them on the server, a player still has the old app for days. With `FourXServerPack`, the client goes by the server's pack all the same:

```gdscript
Client.cost_of_training("guard", 1)    # by the pack in the game, or the one from last time
await Client.sign_in()                 # reads what is new
Client.cost_of_training("guard", 1)    # by the server's pack
```

- **Make lists after `sign_in()`.** The new pack can have more buildings, items or research, so ask for `building_ids()` and the like then. What you got before, such as an item from `find_item()`, still shows the old pack. The ids can be new to the game, so have a name and a picture for one that it doesn't know.
- **After the first time, only what is new is read.** The first start reads every file of the pack, also when the game came with the same one. Each file is a request of its own, one after the other, so a pack in few files is there sooner. It stays on the phone, one for every server. The next start has it at once, also without a connection, and the game's own pack isn't used any more.
- **Never a mix.** A pack is used when all of it is there and nothing in it is damaged. When something goes wrong on the way, the client keeps the pack it had.
- **Nobody waits for long.** After about ten seconds, or twenty when the connection breaks off, the player is in with the pack from before. What was read by then is kept, and the client goes on from there [while the game runs](#a-new-pack-while-the-game-runs). A single file that takes longer than ten seconds never arrives: split it. The log has a warning every time. The result doesn't say which of the two it is. The server decides with its own pack, so an order can be refused although nothing was missing here.
- **Keep the game's own pack readable.** It is all that a player has when the first download fails. When the client can't read it, the log has an error at every start.
- **A pack that the client can't use** changes nothing either, and the log has a warning. That happens when `serverOnly` in the server's `pack.json` names a file that the client needs. It can't do without `resources` and `buildings`, and takes any other file that is hidden for one that the pack doesn't have.

`FourXPackFolder` in its place takes the pack in the game as it is, and asks for nothing. Then update the game and the server together.

### A new pack while the game runs

Players keep a game open for hours. When the server gets a new pack in that time, the client reads it in the background and changes to it:

```gdscript
Client.pack_changed.connect(rebuild_screens)
```

- **When the signal comes, every question is answered from the new pack:** costs, what is missing, the lists of what there is, and the base. It comes once for each change, and never for a pack that was new at `sign_in()`.
- **Make lists and rows anew,** and ask again for everything that came from the pack. A `FourXCost`, a `FourXItem` or a `FourXOffer` that the game holds is of the old one. Ids, jobs, perks, marches and reports stay good, and so do orders that are under way.
- **Some parts have to read again.** What the store, quests, events, VIP, the map, the daily reward, the chances, `alliance.rewards()` and `alliance.build_help()` say has something of the pack in it. So they know nothing at that moment, like right after `sign_in()`: `is_known()`, and for the last two `are_rewards_known()` and `is_build_help_known()`, is false until `changed` comes. The profile, the rest of the alliance, the chats that stay open, the reports, the prizes and the account keep what they know.
- **It comes soon, not at once.** The server names its pack with every answer, and the client asks for nothing only to find out. So a game in which nothing happens hears of it with its next request.
- **An order can be a moment ahead.** Until the client has read the new pack, the server may ask a price that the screen doesn't show yet. An order or a read in that time also brings what the new server says about the base, such as a larger store, a few seconds before the signal.
- **When the new pack can't be read,** the game goes on with the old one, and the log has a warning. The client tries again after ten seconds, and then less and less often. A pack that it can't use isn't tried again.

A game with a `FourXPackFolder` never hears this signal.

## What is taken out

A pack never loses an entry. What the game no longer wants is marked with `"retired": true`: nothing new starts with it, and what a player has of it goes on. A screen that asks for the lists follows by itself:

```gdscript
Client.building_ids()                  # with the old shrine only for a player who has one
Client.missing_for_upgrade("shrine")   # RETIRED, also for a player who has one
Client.quests.all()                    # with an old quest only while it has a step to claim
```

- **The lists leave it out** unless the base has some of it: `resource_ids()`, `building_ids()`, `unit_ids()`, `research_ids()`, `item_ids()` and `role_ids()`. Units also count while they are wounded, on a march or in training, a building or a research while its job runs, an item while its perk works, and a resource while some of it is coming in or the base owes some.
- **A row goes with the last of it.** `base_changed` comes then, as for any other change. So compare the lists at that signal, or ask for them each time. Something can also be taken out while the game runs: that is [a new pack](#a-new-pack-while-the-game-runs), and `pack_changed` tells it.
- **`RETIRED`** is what `missing_for_upgrade()`, `missing_for_training()`, `missing_for_research()` and `missing_for_role()` say then, before all else that is missing. Only what makes no sense at all goes first, such as 0 units. So an empty slot of such a building says it, too. `slots_of()`, the costs and what a level gives stay what the pack says.
- **The store** shows no offer that was taken out, and `buy()` gives `OFFER_UNAVAILABLE` for it.
- **All else goes on.** A job that runs ends as always, units fight, march and heal, items can be used, and levels count for what others require.
- **Of several levels that are each enough,** `any_of` leaves out the ones that nobody can get any more. Whoever has one already doesn't see the entry at all.
- **The client's pack can be older than the server's.** Then nothing is missing here, and the server refuses with `RETIRED`.

## When the player is signed out

The server lets a player in on one phone at a time. When they continue on another one, `session_ended` comes here with the reason `signed-in-elsewhere`, and the client is signed out:

```gdscript
Client.session_ended.connect(func(reason: String) -> void: show_play_here_button(reason))
```

Call `sign_in()` when the player presses that button, and never by yourself. Two phones that both do it by themselves take the base from each other forever. The other reasons are in the help of `session_ended`.

## When the app is too old

Your pack can say how old an app may be, with `minClientVersion` in `pack.json`. The server refuses an older one, and then only an update from the store helps:

```gdscript
Client.update_required.connect(func(min_version: String) -> void: show_update_screen(min_version))
```

- **Show a screen in place of the game,** with a button that opens your page in the store. `min_version` is the oldest version that the server takes on this platform. Say that nothing is lost: this ends no session, and after the update `sign_in()` leads to the same base.
- **It comes once,** at the first refusal, also during `sign_in()`. That gives `CLIENT_UPDATE_REQUIRED`, and so does every order from then on, also those that were on their way. Their results come just before the signal. So ask `is_update_required()` before you show a "Try again" button. An order may have run all the same, when an answer to it got lost before that. The base shows it after the update.
- **It stays like this until the app is started again.** Nothing is sent any more, and `sign_in()` gives the same reason at once. A new `FourXClient` asks the server itself, once.
- **What still works:** a player can `sign_out()`, and [delete their account](#deleting-the-account), also when they were refused while signing in. So keep a button for `account.delete()` on that screen, and don't wait for `account.is_known()` with it: nothing is read any more. After `NO_ANSWER`, let the player ask again, because no signal tells whether it worked. Taking the deletion back needs the new version. When the player goes on on another phone, `session_ended` can still come with the answer to `delete()`.
- **Behind that screen, the client goes on by the clock.** Whoever was in still is, `is_signed_in()` is true, and questions are answered from the last base. `base_changed`, `build_finished` and the like come as before, so don't let them bring the game back over the screen. Nothing new is read, so all of it gets further from the truth.

**Set the version of your game before its first release.** The client tells the server which version it is, and takes that from the project settings: Application > Config > Version. It is empty in a new project. Then the server lets every app in, however old, and the log has a warning at `sign_in()`. How to write it is under [installing](installing.md#in-the-game).

A computer is never too old. To see what an old phone gets, say that it is one, before `sign_in()`:

```gdscript
Client.app = FourXApp.new(FourXApp.ANDROID, "1.0.0")
```

## Ask

Every question is answered at once, without asking the server:

```gdscript
Client.amount_of("food")        # counts up, and stops when the store is full
Client.level_of("barracks")     # 0 while it isn't built
Client.research_level_of("archery")
Client.time_left(build)         # of a job or a perk, right even if the phone's clock is wrong

var cost := Client.cost_of_upgrade("barracks")
for missing in Client.missing_for_upgrade("barracks"):
	show_missing(missing)         # everything at once, not only the first thing
```

A requirement can ask for several buildings of one kind. Each entry of `missing.any_of` has a `count`: "2 farms at level 3" is `count` 2 and `level` 3.

Nothing counts by itself. A screen asks again when it wants to show something newer, for example four times a second with a `Timer`. Don't do it in every frame: that costs battery and shows nothing new.

## What a level gives

Before a player pays for the next level, show what it brings. The content pack says it, so this works at any time, also before signing in:

```gdscript
var level := Client.level_of("farm")
var now := Client.what_building_gives("farm", level)         # null for level 0
var next := Client.what_building_gives("farm", level + 1)    # null after the last level
if next:
	var made: float = now.production_per_hour.get("food", 0) if now else 0.0
	show_change(made, next.production_per_hour.get("food", 0))    # 3,600 → 7,200

Client.last_level_of("farm")                      # how far it goes
Client.what_research_gives("archery", 2)
Client.last_research_level_of("archery")
Client.vip.what_level_gives(3)                    # with its daily_reward
```

All of these are a `FourXBonus`, and so are a [role](#choose-a-role) and a [perk](#perks). One function of a game can show them all:

```gdscript
func show_bonus(bonus: FourXBonus) -> void:
	for grant in bonus.grants:                      # such as {"buildQueues": 1}
		add_line(NAMES.get(grant, grant), bonus.grants[grant])
	for modifier in bonus.modifiers:                # stronger units: "+10 % atk for cavalry when attacking"
		add_modifier(modifier.stat, modifier.percent, modifier.unit_class, modifier.when)
	for effect in bonus.effects:                    # "+20 % gatherSpeed for food"
		add_effect(effect.type, effect.percent, effect.resource_id)
	add_help(bonus.build_help_bonus_seconds)        # more from every help of an ally
```

A building has more, in a `FourXBuildingBonus`: `production_per_hour`, `consumption_per_hour`, `storage`, `protected` (what an attacker can't take), `train_capacity`, `hospital_capacity` and `wounded_percent`. What a level doesn't have is 0 or empty.

- **A level says all that it gives,** not what it adds to the one before. Only the level that the base has counts, so a level can also give less of something. Go through the names of both levels to find what is gone.
- **It is about one building.** Several of one kind add up, see [below](#several-buildings-of-one-kind). Only of `wounded_percent` the highest counts.
- **`production_per_hour` is what the level makes while it runs,** whatever its inputs and the stores are like. What the whole base makes right now is `rate_of()`.
- **No limit isn't 0.** A level that trains units without a limit has `FourXBuildingBonus.UNLIMITED` as its `train_capacity`, a number bigger than any order. A sum with it in is bigger still, so compare with `>=`. A building that trains nobody has 0. A level without a hospital has a `hospital_capacity` of 0 and takes nobody. What the whole base has room for is `hospital_capacity()` of the client.
- **Some grants are limits.** `marchSize`, `rallySize`, `garrisonCapacity` and `transferLoad` have no limit until something gives one. So the first of these takes something away: before it, a march could have any size.
- **`transferTax`** is an effect that costs. Its percents are points on top of the tax, so less is better.
- **Names the game doesn't know.** A grant, a modifier or an effect of a newer engine is there by its name, so have words for that case. One without a percent has 0. Only a grant that isn't a number is left out.
- **Only read what you get.** Its dictionaries and lists are the pack's own, and read-only. Work on a copy from `duplicate()`. Only the `daily_reward` of a VIP level is a copy already.
- **After an update** the server can have more levels than the game's pack. A base can then be on a level for which this gives null.

## Several buildings of one kind

A pack can let a base have three farms or two barracks, each with a level of its own. Each stands in a slot, and slots count from 0. A screen goes through them:

```gdscript
for slot in Client.slots_of("farm"):
	show_farm(slot, Client.level_of("farm", slot))    # level 0 while it isn't built

Client.cost_of_upgrade("farm", 2)
Client.missing_for_upgrade("farm", 2)    # also what the slot itself still needs
await Client.upgrade("farm", 2)          # from level 0, this builds it
build.slot                               # which one a build is about, running or finished
```

- **Without a slot, the first one is meant,** everywhere. In a game with several farms, `upgrade("farm")` upgrades the first one and says nothing about the slot you forgot. So always name the slot of a building that `slots_of()` gives more than 1 for.
- A slot can be locked at first: its level is 0 and `missing_for_upgrade()` has a `PREREQUISITE_NOT_MET`. That is one list of what the slot and level 1 require.
- When a requirement asks for several buildings, they can be in any slots.
- What they make, use, store and add to the queues adds up. So does what they train: one order may be as big as all of them together allow, but they share one queue.
- Two slots can be upgraded at the same time, when a queue is free for each. Each is told with a `build_finished` of its own.

When the pack loses slots in an update, a base can still have buildings in them. They count for everything above, but can't be upgraded any more: the reason is `UNKNOWN_SLOT`. `slots_of()` leaves them out, so a screen that goes through the slots doesn't show them, and a rate can be higher than its farms explain. A game that wants to show them asks `level_of()` for the slots from `slots_of()` on, as far as any older pack had slots. Don't stop at the first level 0, because a slot in between can be empty.

## Do

One call gives one order: `upgrade()`, `train()`, [`heal()`](#healing) or `research()`. It comes back when the server has decided:

```gdscript
var result := await Client.upgrade("barracks")
if not result.ok:
	show_message(result.reason)
```

- `reason` is the engine's code, such as `QUEUE_BUSY`. A newer engine can have codes the game doesn't know, so have a message for any other code too.
- The client sends an order again when its answer gets lost, and waits when the server is busy. It still runs once.
- After half a minute without an answer the reason is `NO_ANSWER`. The order may have run. The base shows it as soon as the connection is back. `SERVER_BUSY` can mean the same, when an answer got lost before the server was busy.
- Free the client only when nothing waits for an order any more, because an `await` on a freed client never ends. An autoload is never freed while the game runs.
- Every call is a new order. Disable the button while one is under way, or a double tap gives two.

## Use items

`item_ids()` gives every item of the pack, and `items_of()` how many the base has. `use_item()` opens crates of resources, starts [perks](#perks), unlocks pictures and frames for the [profile](#the-profile), gives points for [VIP](#vip), opens what gives something [by chance](#random-rewards), and uses speed-ups on a job of `builds()`, `trainings()` or `researches()`, or on that of `healing()`:

```gdscript
await Client.use_item("food-crate", 3)
await Client.use_item("speed-up", 1, build)

Client.missing_for_item("speed-up", 1, build)    # empty when it can be used
```

A job that a speed-up ends comes with `build_finished`, `training_finished`, `healing_finished` or `research_finished`, like any other. When it ended just before the tap, the reason is `INVALID_TARGET` and nothing is spent.

Every item that is used is spent, also when a store is full or fewer speed-ups would have done. `find_item()` says what one of them does, so a game can warn the player first:

```gdscript
var crate := Client.find_item("food-crate")
var room := maxf(0.0, Client.storage_of("food") - Client.amount_of("food"))
var lost := maxf(0.0, crate.resources["food"] * count - room)

var speed_up := Client.find_item("speed-up")
var fits := speed_up.works_on(build.queue())
var enough := ceili(Client.time_left(build) / speed_up.seconds)
```

A newer engine can have kinds of items that this version of the client doesn't know. A pack that has them loads, the items are in `item_ids()` and counted, and orders can cost them. But `is_supported()` is false, and `use_item()` gives `ITEM_NOT_SUPPORTED` without asking the server, so nothing is spent.

### Random rewards

An egg, a crate or a wheel gives something by chance. It is an item with the `effect` `FourXItem.DROP`, used like any other, up to 10,000 at once. The server rolls, never the phone. The result of `use_item()` is a `FourXOpening`, which says what came of it:

```gdscript
var opening := await Client.use_item("golden-egg", 10)
if opening.ok:
	for entry_id in opening.entries:               # what came up, such as {"rare-hero": 1, "dust": 9}
		show_card(entry_id, opening.entries[entry_id])
	show_gains(opening.reward)                     # what the base really got
	show_debt(opening.debt_paid)                   # empty for nearly everybody
else:
	show_message(opening.reason)
```

What can come out, and how likely it is, is under [the chances](#the-chances).

- **The base has it already** when the result comes, so start the show from the result and not from `base_changed`, which comes just before. An animation can take as long as it likes.
- **`entries`** has the ids from the server's table, in the order of the table, and how often each came up. One that gives nothing is there too. The game needs its own words and pictures for them, and something to show for an id it doesn't know, because the server's table can be newer.
- **`reward` can be less than what came up.** Resources first pay what the base owes after a refunded purchase, and that is in `debt_paid`. Then they stop at the storage limit. What a full store turned away is lost, and the server doesn't say how much it was. Items always arrive in full.
- **A lost answer changes nothing.** The client asks again, and the server gives the same result without rolling again. Only after `NO_ANSWER`, `SERVER_BUSY` or `ANSWER_UNREADABLE` may something have been opened that no result tells of. The base has it as soon as it can be read.
- **An egg out of an egg** stays in the base until the player opens it.
- **Every other item** gives a `FourXOpening` too. It is a `FourXResult`, and nothing is in its `entries`, its `reward` or its `debt_paid`. To put the result of another order into the same variable later, write `var result: FourXResult = await Client.use_item(...)`. With `:=` it only takes openings, and Godot says so only when the game gets there.

### The chances

Both app stores ask a game to show the chances of what it sells for money. `drops` is the [part](#beside-the-base) that has them, for every item with the `effect` `FourXItem.DROP`, and how long it is until something good comes for sure:

```gdscript
var drops := Client.drops

drops.changed.connect(redraw)
for chance in drops.chances_of("golden-egg"):      # in the order of the server's table
	add_line(NAMES.get(chance.entry_id, "?"), "%s %%" % chance.percent, chance.reward)
	if chance.is_guaranteed:
		mark_line(chance.entry_id)

var within := drops.guaranteed_in("golden-egg")    # 0 without a guarantee
if within > 0:
	show_guarantee(within)                           # "a hero within 12 more", and 1 is the next one

if not drops.refusal_of("golden-egg").is_empty():
	hide_buy_button()                                # nobody can say the chances
elif not drops.is_known("golden-egg"):
	show_loading_sign()                              # the chances, or only the guarantee, are on their way
```

- **The chances come before the guarantee.** So for a moment, or for as long as only the second read fails, `chances_of()` has them, `is_known()` is false and `guaranteed_in()` is 0. `is_guaranteed` marks its entries by then, so a game can say that there is a guarantee and that its count isn't known yet.
- **No chances have a reason.** While the first answer is on its way, `chances_of()` is empty, `is_known()` is false and `refusal_of()` is empty. Then `refusal_of()` says why it stays empty: `ODDS_HIDDEN` for a table that hides its chances, `UNKNOWN_DROP` for one that the server doesn't have, and after half a minute without an answer why the read failed, such as `NO_ANSWER`. On a slow line, a very long list can take that long too. Don't sell an item for money while there is one. The client goes on trying after a failed read, for as long as a screen asks. What it knew before stays there, until the server has [a new pack](#a-new-pack-while-the-game-runs).
- **Show `percent` as it is.** It has up to 4 decimals, and the server has rounded it. With fewer, something rare would show as 0, and what the player reads would no longer be what the server says. Because of the rounding, the sum can be a hair off 100.
- **A guarantee isn't in the chances.** They are those of an ordinary roll. So show the guarantee beside them: `is_guaranteed` marks the entries it is about, and one of these comes within `guaranteed_in()` more. When any of them comes up sooner by luck, the count starts again.
- **It is right after every opening.** Once a game has asked for a count, every opening reads the counts again before it gives its result. So the result comes one answer later, but `guaranteed_in()` fits it. `base_changed` comes before that. A game that never asks reads nothing, and neither does an opening when the game has only asked about tables without a guarantee.
- **Some items count together,** when the server's table says so: then a small key brings the big one closer, too.
- **`reward`** is what comes up, before a debt or a full store takes something of it.
- **A list of crates can ask at every redraw.** One request goes out for every table, and its answer holds for 5 minutes. Only an update of the server's pack changes it.
- **The game's pack says which table an item rolls on.** When an update of the server lets it roll on another one, a game with the old pack shows the chances of the old one. So update both together, or let the client take [the server's pack](#the-servers-pack).

The tables are in `drops.json`, or a folder `drops/`, in the server's content pack. **They belong on servers only:** they can hold chances that players aren't meant to see. The client never reads them from the pack, and one that has them loads as well, so [leave them out](installing.md#in-the-game) of the game you export. Only the [fake server](fake-server.md) needs them.

### Perks

A perk is an item that works for a time, such as a second builder for two days. It is used like any other item, one at a time:

```gdscript
await Client.use_item("second-builder")

for perk in Client.perks():                        # the running ones, oldest first
	show_perk(perk.item_id, Client.time_left(perk))

var item := Client.find_item("second-builder")
item.seconds                                       # how long it works
item.grants                                        # what it gives, such as {"buildQueues": 1}
item.modifiers                                     # how much stronger it makes units
```

It gives the same kinds of things as [a level](#what-a-level-gives).

What a perk grants counts from the moment it starts to the moment it ends, also without a connection. After a sleep, the first answer of the server brings the time up to date. Jobs that are running when a perk ends go on, but new ones have to wait until there is room again.

**Perks of one group don't add up.** Using one while another of its group runs ends that one, and what it had left is lost. The same goes for using the same perk again: it starts anew and doesn't get longer. So show that before the player taps:

```gdscript
var running := Client.perk_replaced_by("second-builder")
if running:
	ask_first(running.item_id, Client.time_left(running))
```

`perk_ended` tells when a perk is over, also when something ended it before its time, as an attack on another base ends the player's own shield. It doesn't come for a perk that was replaced or used again.

## Choose a role

A role is a class that a player picks once, for good: the server can't change it later. So show what each one gives, and let the player confirm it. That is the same kinds of things as for [a level](#what-a-level-gives):

```gdscript
for role_id in Client.role_ids():
	add_title(NAMES[role_id])
	show_bonus(Client.find_role(role_id))    # its grants, modifiers and effects

Client.role()                         # "" before they chose
Client.missing_for_role("mason")      # empty when it can be chosen
await Client.choose_role("mason")
```

`grants` are capacities, by the engine's names, and they add up. The client counts `buildQueues`, `trainingQueues`, `researchQueues`, `marches`, `marchSize` and `rename` in what it says about orders from the moment the role is chosen. `hospital_capacity()` has what it changes about the [hospital](#the-wounded) from then on, too. Everything else a role gives works on the server. The client says what it is, and [not what it comes to](#what-it-doesnt-do-yet).

What a role is called and how it reads to a player is the game's own, by its id. A pack without roles gives no ids.

## Listen

```gdscript
Client.build_finished.connect(func(build: FourXBuild) -> void: play_sparkles(build.building_id))
Client.training_finished.connect(_on_training_finished)
Client.healing_finished.connect(_on_healing_finished)
Client.research_finished.connect(_on_research_finished)
Client.perk_ended.connect(_on_perk_ended)
Client.base_changed.connect(redraw)
Client.pack_changed.connect(rebuild_screens)
Client.update_required.connect(show_update_screen)
Client.connection_lost.connect(show_offline_sign)
Client.connection_restored.connect(hide_offline_sign)
Client.session_ended.connect(show_play_here_button)
```

Each finished job and each perk that ended is told once, also when that was while the phone was asleep or offline. What ended while the game was closed isn't told. The base simply has it when the player comes back.

### Live updates

The server can tell by itself what is new in the player's [alliance](#the-alliance), over a WebSocket that stays open while the player is in. A game has nothing to do for it:

```gdscript
Client.alliance.changed.connect(redraw)    # as without it, only sooner
```

- **What comes at once:** who joined or left, that the player was let in or sent away, that the alliance has ended, and a new announcement. The [chat](#chat) of the alliance becomes that of the new one, or empty, but new messages in it aren't told. All of it shows within about a second, on a screen that asks. Everything else still comes when the client asks again, also in the alliance: who asks to join, ranks, titles, another name or leader, and build help.
- **It only makes things faster.** A message just says what may be old, and the client reads that as before. So nothing is lost when the server has no live updates, a network lets no WebSocket through, or the connection breaks. The client opens another one, after pauses that grow up to ten minutes.
- **What nobody looks at isn't read,** also when there is news of it. Many messages in one moment lead to one read.
- **An app in the background has no connection.** It opens one when the player is back, and reads what may have changed.
- **When the player goes on on another phone,** `session_ended` mostly comes at once, and not only with the next request.

To do without it, say so before `sign_in()`:

```gdscript
var connection := FourXHttpConnection.new("https://play.example.com")
connection.has_live_updates = false
```

Do that for a game in a browser, which can't have it, and for a server that has none, such as one with `LIVE_ENABLED=false`. The client gets by with it, but Godot writes an error into the log every time that a server refuses a WebSocket. What your server needs is under [installing](installing.md#live-updates-on-your-server).

## Beside the base

What isn't about the base itself has a **part** of its own, behind a property of the client. The daily reward is one, and every part works the same way:

```gdscript
var daily := Client.daily_reward

daily.changed.connect(redraw)     # it has read something new
daily.is_known()                  # false until the server has answered
daily.is_waiting()                # today's reward can be claimed
daily.streak()                    # days in a row
daily.next_reward().resources     # today's before the claim, tomorrow's after it
daily.next_vip_points()           # the VIP points that come with it

var claim := await daily.claim()
if claim.ok:
	show_gains(claim.reward)        # what the base really got
else:
	show_message(claim.reason)
```

- **Ask.** A part answers at once from what it knows. When it knows nothing yet, or that may be old, asking also makes it read again in the background, and `changed` tells when it has. So let a screen ask while it is shown, a few times a second like for the base. That sends one request, not one for every question, and a part nobody asks sends none. Only [VIP](#vip) and [build help](#build-help) read something by themselves.
- **Do.** An order gives ok or a reason, like one on the base. When its result is there, the part and the base are both up to date. Only if the connection fails right after the order ran, the result comes half a minute later without that.
- **Listen.** Connect to `changed` whenever you like, also before signing in. It lasts for as long as the client does, whoever is signed in.

Before signing in and after signing out a part knows nothing: its answers are 0 or empty. Without a connection it keeps what it knows, and reads again once there is one. [A new pack](#a-new-pack-while-the-game-runs) makes most parts begin anew, too.

A **reward** is resources and items by their id. A **claim** is the result of an order that gives one. Its reward can be less than what was promised, because resources stop at the storage limit, and a debt after a refunded purchase is paid first: a full store gives `{"food": 0}`. What comes [by chance](#random-rewards) has a result of its own. The claim of a daily reward also has the `vip_points` that came with it.

## VIP

`vip` is the part for the ladder that a player climbs for good, with points from the store, from items and from the daily reward:

```gdscript
var vip := Client.vip

vip.level_reached.connect(show_fireworks)       # with the new level
vip.changed.connect(redraw)

show_level(vip.level(), vip.points())           # everybody starts at level 0
if vip.level() < vip.last_level():              # which is 0 for a game without VIP
	bar.min_value = vip.points_for(vip.level())
	bar.max_value = vip.points_for(vip.level() + 1)
	bar.value = vip.points()

await Client.use_item("vip-points-50")          # find_item() says how many: vip_points

var reward := vip.daily_reward()                # of this level, null when it gives none
if reward:
	show_reward(reward.resources, reward.items)
claim_button.disabled = not vip.is_waiting()    # whether today's can be claimed
var result := await vip.claim()                 # ok, or a reason such as "ALREADY_CLAIMED"
```

- **A level is told once,** whatever the screen shows, and a moment after the result of the order that brought it. Only while `vip.claim()` is under way too can it come before the result of a purchase or of the daily reward. When one order skips some levels, it is told once with the last one. When the answer to the order got lost, it is told as soon as the client can read again. What was reached while the game was closed or the player was signed out isn't told, but a [report](#reports) of the kind `VIP_LEVEL` says so. When only the read of the level fails, or the connection was gone for long right after signing in, a level can be told late or not at all.
- **It reads by itself.** For that, the client reads the level when the player signs in, and after every purchase, every claimed daily reward, every item that gives points and every `vip.claim()`. Other orders cost nothing, and a game without VIP reads nothing. A new day alone reads nothing either: only `is_waiting()` does then, and only while the level gives something.
- **What a level gives,** also one that the player doesn't have yet, is in [`vip.what_level_gives()`](#what-a-level-gives). The one that the player has counts at once in what the client says about orders: queues, marches, the right to a new name, and offers of the store that ask for a level. Levels don't add up, so one can also give less of something than the one before.
- **A reward every day.** Many levels give one. It waits until the player claims it, and a day that was missed is gone. A new day starts like that of the daily reward, and `is_waiting()` turns true by itself for a screen that keeps asking. The level at the moment of the claim counts: a new level changes what waits, and gives nothing more once a day was claimed.
- **What came in** isn't in the result of `claim()`, because the server only answers with the base. It can be less than `daily_reward()` says, because stores have a limit. The [report](#reports) of the kind `VIP_DAILY_REWARD` has it a moment later.
- **The server's level counts.** After an update, its ladder can be another one than that of the game's pack. `level()`, `points()` and the points for the next level are always the server's. The other numbers of `points_for()` come from the pack, moved where they wouldn't fit. So `points()` is never outside of a bar like the one above. `daily_reward()` is from the game's pack too. When that has none for the level, it is null and `is_waiting()` is false, although the server may give one: `claim()` gets it all the same. When only the game's pack has one, `is_waiting()` stays true and `claim()` is refused with `NO_VIP_DAILY_REWARD`.

## Quests

Quests are a part too. They tell the player what to do next, and every step has a reward:

```gdscript
Client.quests.changed.connect(redraw)

show_badge(Client.quests.waiting())     # rewards that can be claimed now

for quest in Client.quests.all():       # locked ones too, in the pack's order
	add_title(NAMES[quest.id])            # what it is called is yours
	if quest.reset != FourXQuest.NEVER:
		add_countdown(Client.quests.time_left(quest))
	for step in quest.steps:
		add_step(step.progress, step.goal, step.reward, step.is_waiting)

var claim := await Client.quests.claim(quest.id, step.index)
```

- **Two kinds of steps.** Some count what the player does: 3 of 10 units. Others ask for levels: 1 of 2 things are there, such as the hall at level 2, and `missing` says what the other one is. Both have `progress` and `goal`, so a bar works for either. `progress` can go past the goal. Two farms at level 2 are one thing to have, not two: the step says 0 of 1 until both are there, and `count` in `missing` says how many it takes.
- **Claims.** `is_waiting` is true when a reward can be claimed now. The steps of a quest can be claimed in any order.
- **Locked quests.** `is_locked` says that nothing counts yet. `missing` has the levels that open it, and `waits_for` the quest whose rewards all have to be claimed first.
- **Starting over.** Daily quests start over with the game's day and weekly ones with its week. What was reached and not claimed by then, the server pays by itself, and the base shows it without a word from the game. No signal says what it was, but a [report](#reports) does.
- **A quest that starts later** has an `availableFrom` in the pack. It is in `all()` from that moment on: the client reads the quests once then, also after a sleep, but only while a screen asks. Before that a claim is refused with `QUEST_UNAVAILABLE`. `waits_for` can name such a quest already. When `serverOnly` in the server's `pack.json` hides `quests.json`, the client doesn't know the moment, and the quest is there after the next read: an order, a job that ends, a new day, or `sign_in()`.
- **A quest that was [taken out](#what-is-taken-out)** is in `all()` only while it has a step to claim. What happened before that still counts for it, and nothing after it.
- **The server counts,** so quests are right a moment after an order, a job that ended, a march that moved or the daily reward. Until that answer is in, they show what was true before.
- **After an update** the server can have a quest that the game has no name for yet. It is in `all()` like any other, so have words for that case. When only the server's pack has quests that start over, the base shows what they paid with its next read.

## The map

`map` is the part for the map that the base stands on, with the bases of all players there, hostile armies and places to gather from. An area is a `Rect2i` in tiles, and the first tile is at (0, 0). Ask for what the camera shows:

```gdscript
func _draw() -> void:
	var area := area_of_the_camera()
	for base in Client.map.bases_in(area):
		draw_base(base.tiles, base.name, base.avatar, base.is_own)
	for spawn in Client.map.spawns_in(area):
		draw_army(spawn.tile, spawn.encounter_id, spawn.level, spawn.is_there)
	for node in Client.map.nodes_in(area):
		draw_node(node.tile, node.resource_id, node.left, node.occupied_by)


Client.map.changed.connect(queue_redraw)
Client.map.size()                 # in tiles
Client.map.home()                 # the tiles the player's own base stands on
Client.map.is_known(area)         # false until all of the area was read once
```

- **Ask as often as you draw, and move the camera as you like.** The client reads the map in pieces of up to 40 × 40 tiles, one after the other: first what nobody has seen yet, and what is nearest to the middle of the area. What the camera has left behind isn't read any more. A screen that shows about 12 × 20 tiles needs one to four pieces.
- **Keep asking while the map is on the screen,** at least twice a second. What other players do shows after about 10 seconds, when the client has read the piece again. A map that nobody asks for sends nothing.
- **An area can reach over the edge of the map.** There is nothing, and nothing to wait for.
- **What comes back by the clock isn't told.** A beaten army has `seconds_until_back` and an empty node `seconds_until_full`. When that time is over the next question has it back, also without a connection. So draw the map a few times a second even when nobody moves it.
- **What you get is how it was when you asked.** The army of a spawn, its reward and what a full node holds are in it too. They come from the content pack, so only read them.

`is_known()` without an area is about `home()`, so a loading screen can ask it like any other part.

## The store

The store is a part too. It sells the offers of the server's pack for resources and items:

```gdscript
Client.store.changed.connect(redraw)

for offer in Client.store.offers():     # also what can't be bought now, in the pack's order
	add_title(NAMES[offer.id])            # what it is called is yours
	add_price(offer.cost, offer.reward)
	if offer.limit != FourXOffer.UNLIMITED:
		add_stock(offer.remaining, offer.limit)
	if offer.reset != FourXOffer.NEVER:
		add_countdown(Client.store.time_until(offer.resets_ms))
	for missing in Client.store.missing_for(offer.id):
		show_missing(missing)               # everything at once, the server's reason first

var result := await Client.store.buy("crate-deal")
```

- **Times.** An offer has three moments: `begins_ms`, `ends_ms` and `resets_ms`, when its limit starts over. `time_until()` gives the seconds until each: 0 when it is over, `INF` when it never comes. `is_on_sale` says whether now is between the first two. Everything changes at its moment for a screen that keeps asking, also without a connection.
- **Locked offers.** `locked_by` has the levels that are missing to open an offer, by what the base has now. A level that was just reached opens it at once. An entry without `any_of` asks for the [VIP](#vip) level `needed`. Until `vip.is_known()`, the client goes by the last word of the server for that one. While a level is missing too, the server doesn't say which of the two it is, so the player may have that VIP level already.
- **One tap, one purchase.** While a purchase is under way, another `buy()` of the same offer buys nothing more and gives the same result. A call after the result is another purchase, and on a fast connection that can be a tenth of a second later. So keep the button off for a moment longer. To buy several, wait for each. After `NO_ANSWER` the purchase may have run, like any order. The store and the base show it once the connection is back, so let the player look before they try again.
- **Refused at the last moment.** Right after an offer began, its limit started over or a level opened it, a server whose clock is a little behind can still refuse with `OFFER_UNAVAILABLE`, `PURCHASE_LIMIT_REACHED` or `OFFER_LOCKED`. Nothing is spent. The offer shows as closed again and opens a moment later.
- **After an update** the server can sell something that the game has no name for yet, or at another price. The game's own `store.json` plays no part in it. `offers()` has the prices of the last read, and a screen that keeps asking reads again after 5 minutes at the latest. Until then a purchase costs what the server says now, because an order can't name the price the player saw.
- **Only read what you get.** The part answers from the same offers, so work on a copy of `locked_by` or `reward`.

The base gets only what its storage has room for, and the rest of the reward is lost. So warn the player before they buy:

```gdscript
var gain: int = offer.reward.resources.get("food", 0)
var room := maxf(0.0, Client.storage_of("food") - Client.amount_of("food"))
var lost := maxf(0.0, gain - room)
```

The answer to a purchase doesn't say what it really gave. The server files a [report](#reports) about it, which does. So right after one, show what was bought and what the base has now, such as "Harvest deal bought" and the new amount of food. Don't count `reward` up as a gain, and don't take the difference of two amounts for it: production and the price are in that too.

## Marches

`marches` is the part for the units that the base sends out. A march walks to a hostile army on the map, fights it, and walks home with what is left of it and the reward:

```gdscript
var army: Dictionary[String, int] = {"guard": 20, "archer": 5}    # leave out what has 0

Client.marches.travel_seconds(spawn.tile)                 # one way
Client.marches.missing_for_spawn(spawn.id, army)          # empty when it can leave
await Client.marches.send_to_spawn(spawn.id, army)        # the units leave the base at once

Client.marches.limit()                                    # how many may be out at once
Client.marches.size_limit()                               # the most units in one, 0 without a limit
```

A map draws those that are out. Ask as often as you draw, because that sends nothing:

```gdscript
for march in Client.marches.all():                        # also the last few that came home
	if march.phase != FourXMarch.HOME:
		draw_march(Client.marches.position_of(march))       # in tiles, such as (3.5, 0.5)
		draw_countdown(Client.marches.time_left(march))     # there first, and then back home

await Client.marches.recall(march)                        # until it arrives, or while it gathers
```

And two signals tell what happened, each once for every march and in the order it happened:

```gdscript
Client.marches.arrived.connect(func(march: FourXMarch) -> void:
	show_fight(march.outcome, march.losses))

Client.marches.returned.connect(func(march: FourXMarch) -> void:
	show_gains(march.reward))
```

- **`outcome`** is `WON`, `LOST`, `DRAW`, `NO_TARGET` when nobody was there any more, or `RECALLED`. Only the server knows it, because another player can get there first. So it is empty until the client has read it: a moment after the arrival, or once there is a connection.
- **When `returned` comes, the base has everything:** the units that are left, the items, and the resources that the stores had room for. `reward` is what the content pack promises, so a full store can have taken less. The [report](#reports) of the march says what it really was, a moment later.
- **Some of `losses` may only be [wounded](#the-wounded).** The march doesn't say who, because that is decided when it is home. Its report does.
- **When `losses` is all of `army`, nobody walks home,** although the march is there until its time is over. A game may want to draw nothing then.
- **A march that was called back on its way never arrives.** It takes as long to come home as it has walked, and only `returned` tells of it.
- **A beaten army is gone for a while,** for every player. The map shows that right after `arrived`. A march can still be sent there, and fights if the army is back by the time it arrives.
- **Some armies only a rally can fight.** `is_rally_only` of a `FourXMapSpawn` says so before the player picks units. The add-on has no rallies yet.
- **What you get is how it was when you asked.** Only read it, as on the map.
- **What makes units stronger counts from the moment they leave.** A research that ends while they walk doesn't help them any more.

### Gathering

A march can also walk to a node, a place on the map to gather from. It gathers there until it can carry no more or the node is empty, and walks home by itself:

```gdscript
Client.marches.capacity_of(army)                          # how much these units can carry
Client.marches.missing_for_node(node.id, army)            # empty when it can leave
await Client.marches.send_to_node(node.id, army)

if march.phase == FourXMarch.GATHERING:
	show_haul(Client.marches.gathered_by(march), march.resource_id)
	draw_countdown(Client.marches.time_left(march))         # until it leaves the node

await Client.marches.recall(march)                        # it leaves with what it has

Client.marches.gathered.connect(func(march: FourXMarch) -> void:
	show_left_node(march.node_id, march.reward.resources))
```

- **Three signals tell of it,** in this order: `arrived`, `gathered` when it leaves the node, and `returned`. Each comes once, also when all of it happened in one sleep. For a march to a node `node_id` is set, and `spawn_id` is empty.
- **It may find nothing to gather.** When the node is empty, `arrived` has the outcome `NO_TARGET`, and when another march of the player or of an ally is there, `OCCUPIED`. Then it comes home with nothing, and `gathered` doesn't come.
- **Sending an army to another player's node attacks them.** The two marches fight when it arrives, unless the players are allies at that moment. So look at `occupied_by` of the node first, and warn the player. See [below](#two-players-at-one-node).
- **How long it stays is known when it is there.** Until then `returns_ms` leaves the time at the node out. Without a connection, a march that has arrived stays `OUTBOUND`, with 0 seconds left, until the server has said that it gathers.
- **It can leave sooner than it says,** when it is called back or somebody fights it for the node.
- **What it can carry and how fast it gathers is fixed when it leaves.** A role or a level that comes later changes neither.
- **`gathered_by()` is worked out by the client** until the march has left its node, because the server doesn't say it. For a march sent from here it is right. It can be off when such a level came in before the client heard of the march: when another phone sent it, after a restart, or when the first answer to the order got lost. A fight can take some of it, too. After the march has left it is what it really took.
- **An army can be sent that carries nothing.** The server doesn't refuse it, and it turns around at once. So warn the player when `capacity_of()` is 0.
- **A full store takes less,** and the rest is lost. The [report](#reports) of the kind `march.gathered` has both in its `payload`: all that was gathered in `result.gathered`, and what came in as `reward`. Quests and events count all of it.
- **The node loses it when the march leaves.** Until then `left` on the [map](#the-map) stays the same, and `occupied_by` says who is there. Both are right soon after `arrived` and `gathered`.

### Two players at one node

Whoever arrives first has the node. When another player's march arrives, the two fight, and the winner has it and goes on with the units that are left:

```gdscript
Client.marches.arrived.connect(func(march: FourXMarch) -> void:
	if march.node_id and march.outcome in [FourXMarch.LOST, FourXMarch.DRAW]:
		show_beaten_off(march.losses))                          # it doesn't get the node

Client.marches.gathered.connect(func(march: FourXMarch) -> void:
	if march.losses == march.army:
		show_driven_off(march.node_id)                          # nobody walks home
	elif not march.losses.is_empty():
		show_fallen(march.losses))                              # it won, and brings what they carry
```

- **While a march gathers, the server doesn't say whether it had to fight.** Its `outcome` and `losses` are empty then, and `army` stays what left the base. Both are known when it leaves the node, so don't show it as unharmed before that.
- **The player hears of it a little later.** Nobody tells the client when somebody else arrives. So it reads the base every half minute while a march gathers, and at once when the [map](#the-map) shows somebody else at the node, or nobody. That takes about 10 seconds for a screen that shows the node. After a sleep or without a connection it comes with the next answer, and only once.
- **A march that won can carry less.** `time_left()` gets shorter with the next read of the base. `gathered_by()` can go down then, because whoever is left drops what is too much for them, and leaves at once. It never says more than the army could carry when it left.
- **A march that is driven off brings nothing.** `gathered` comes with an empty `reward`, and `returned` when it would have been home.
- **A draw leaves the node to the one who was there first.** When nobody of them is left either, it is free.
- **What makes units stronger counts from the moment they leave,** for both sides. The one who arrives attacks.
- **Allies don't fight.** What counts is whether they are in one alliance when the second one arrives. That one finds the node `OCCUPIED`.
- **The inbox has every fight.** The one who was at the node gets a report of the kind `march.attacked` for each, dated the fight. `players` has the attacker, and `payload` the `result` of the fight, seen from the attacker, and what was dropped as `lost`. Its `id` is that of the attacker's march. The other one's report comes when the march is home: `march.fought`, or `march.gathered` when it won. All of them are plain [reports](#reports), so who was only [wounded](#the-wounded) is in the `payload` of the last two, as `wounded`.

## Formations

A formation is a line-up of units that the player saves once and sends again with one tap. A base has one for every march that may be out at once, counted from 0:

```gdscript
Client.formations.changed.connect(redraw)

for army in Client.formations.all():                      # units and how many, {} when nothing is saved
	add_line_up(army)

Client.formations.find(0)                                 # the army of the first one
Client.formations.missing_for_change(0, army)             # empty when it can be saved
await Client.formations.set_army(0, army)                 # {} clears it

var at_home := Client.formations.units_at_home_for(0)     # what of it could go right now
await Client.marches.send_to_spawn(spawn.id, at_home)
```

- **A formation takes no units.** It only says who would go. So it can name more than the base has, and two can name the same ones. Show what is at home next to what is saved.
- **`units_at_home_for()` can be more than one march may have.** Which units stay behind then is for the player to choose, so the client doesn't. `missing_for_spawn()` says `MARCH_SIZE_EXCEEDED`, with both numbers. Units that can't fight or that the pack doesn't have are left out, and when nobody is at home it is empty, which `missing_for_spawn()` calls `INVALID_COUNT`.
- **How many there are can change,** like `marches.limit()`. When a perk ends that let one more march leave, the last formation is gone from `all()`. The server keeps its army, and it is back with the next such perk. But **saving another formation in the meantime makes the server forget it,** and so does letting another one guard the base. A game may want to say so.
- **A unit that an update took out of the pack** can still be in a formation. `all()` and `find()` show it like the server does. Save the line-up without it, because the server refuses it with `UNKNOWN_UNIT`.
- **What you get is yours.** Changing it changes nothing in the client. Give it to `set_army()` for that.

### The garrison

Formations can also guard the base while the player is away. Without one that does, a base that is attacked defends itself with nobody:

```gdscript
await Client.formations.set_defending(0, true)            # false: not any more
Client.formations.is_defending(0)

var garrison := Client.formations.garrison()              # who would defend the base this moment
```

- **It follows by itself** when units are trained or healed, sent off or come home, and when formations come and go. Ask again after `changed`, like for everything else.
- **No unit counts twice,** also when two formations that guard the base name it. One that guards the base can still be sent away. Then it is missing. [The wounded](#the-wounded) aren't at home either.
- **An empty garrison has two reasons.** Either `is_defending()` is false for all of them, or those that guard the base have nobody at home. An empty formation can guard it, too, and helps nobody. A game may want to warn, with other words for each.
- **Ticking sends the whole formation,** so the server checks its army again. With a unit that an update took out of the pack, both `true` and `false` are refused with `UNKNOWN_UNIT`. `missing_for_change(0, Client.formations.find(0))` says it before. Save the line-up without that unit first. Tell the player to: `garrison()` has the unit, like on the server, but the server can't work out a fight with it.
- **The army and the guarding don't undo each other,** also when the player changes both at once.

## The wounded

A lost fight doesn't have to cost every unit. When the base has a hospital with room, some of those who fell come back wounded:

```gdscript
Client.wounded_of("knight")                  # how many lie in the hospital
Client.hospital_capacity()                   # the most it holds, all kinds together. 0 without one

for unit_id in report.losses:                # of a FourXMarchReport
	var wounded: int = report.wounded.get(unit_id, 0)
	show_fallen(unit_id, wounded, report.losses[unit_id] - wounded)    # the rest died
```

- **Who is wounded** is decided when the march is home, with the hospital of that moment. So one that is finished while the units walk still helps them. When `returned` comes, `wounded_of()` has them. Only the [report](#reports) says whom this march brought, a moment later. For a march to a node that is a plain one, with `wounded` in its `payload`.
- **`losses` has them all,** dead and wounded. So don't add `wounded` to it.
- **How many** is a percent of each unit's losses, rounded down, so a single one that falls is dead unless that is 100. [What a level gives](#what-a-level-gives) says it as `wounded_percent`. When the hospital gets full, the units come in the order of their ids, and the rest die.
- **The wounded aren't in `units_of()`.** They can't march until they are [healed](#healing).
- **`hospital_capacity()` is the server's number,** with everything in it that buildings, research, the role and the VIP level change. So it can be another one than the levels of the buildings add up to. Right after a `build_finished` it can still be the old one, so ask again at every `base_changed`.
- **A hospital can shrink,** for example with a role that takes room away. Nobody has to leave then, so there can be more wounded than `hospital_capacity()`. Nobody new gets in until there is room again.

### Healing

Healing the wounded usually costs less than training new ones. It is an order like training, for some units of one kind:

```gdscript
var cost := Client.cost_of_healing("knight", 4)
Client.missing_for_healing("knight", 4)      # empty when it can start
await Client.heal("knight", 4)

var healing := Client.healing()              # null while nobody is being healed
if healing:
	show_healing(healing.unit_id, healing.count, Client.time_left(healing))
```

- **One job at a time,** for the whole base and whatever unit it is. Nothing gives a second one, so the next order is refused with `HEAL_BUSY` until it is over.
- **It costs and takes a share of what training them does,** each rounded up for all of them together. The content pack says how much, and half when it doesn't. So healing four at once can cost less than one after the other. It never costs items.
- **They keep their places.** `wounded_of()` doesn't count those being healed any more, but they take up room in the hospital until they are well. So it can be full with fewer wounded than it holds. The places taken are `wounded_of()` of every unit, plus the `count` of `healing()` while there is one.
- **All of them are well at the same moment.** Then `healing_finished` comes, they are in `units_of()` again, and there is room for others.
- **It needs no hospital,** only the wounded.
- **Quests and events don't count it,** and no report tells of it, because the base had these units before.
- **A speed-up ends it sooner,** when `works_on(healing.queue())` of the [item](#use-items) says so.

## Timed events

An event runs for an hour or a week, and what the player does during it scores points. The operator of the game says when one runs. Events are a part too:

```gdscript
Client.events.changed.connect(redraw)

for event in Client.events.all():            # the one that begins first at the front
	add_title(NAMES[event.template_id])        # what it is called is yours
	add_countdown(event.state, Client.events.time_left(event))
	add_points(event.points)
	for missing in event.missing:              # what to reach before anything scores
		show_missing(missing)
	for tier in event.tiers:
		add_tier(tier.points, tier.reward, tier.is_reached, tier.is_claimed)
		if tier.is_waiting:
			add_claim_button(event.id, tier.index, Client.events.time_to_claim(event))

show_badge(Client.events.waiting())          # how many rewards can be claimed now

var claim := await Client.events.claim(event_id, tier_index)
if claim.ok:
	show_reward(claim.reward)                  # what the base really got
```

- **States.** `state` is `FourXEvent.UPCOMING`, `ACTIVE` or `ENDED`. The rewards of an event that has ended can still be claimed for a while, and then it is gone from `all()`. One that leaves no time to claim is never `ENDED`: it is gone as soon as it ends, so don't wait for that state to show a result. `time_left()` is the time until the next of these changes. They come at the right moment for a screen that keeps asking, also without a connection. After a sleep, the first answer of the server brings the time up to date. No signal tells about them.
- **How to score** is for the game to say, by `template_id`. The client doesn't know the rules of an event.
- **The server counts,** so points are right a moment after an order, a job that ended or a march that moved. Until that answer is in, they show what was true before.
- **New events come without a word.** While a screen asks, the client reads them once a minute, so one that the operator has just added shows by then. Those of a schedule are there from a day before they begin.
- **One template can run several times,** also at the same time. `id` tells the runs apart, so remember by it which one a player has open.
- **After an update** the server can have an event that the game has no name for yet. The game's own `events.json` plays no part in it.
- **Rewards.** Each tier can be claimed once, as soon as it is reached, also while the event still runs. `time_to_claim()` says until when. `waiting()` goes down by itself when an event is gone, also without a connection.
- **What nobody claimed, the server pays** when the event is gone: all of it at once, and as much as the stores have room for at that moment. The base has it a moment later, within 5 seconds, and `base_changed` comes. A [report](#reports) says what it was. The client knows that something was left to pay from the last time a screen asked for the events since signing in. So ask `waiting()` on the main screen. For an event that nobody has asked about, and for what the player's alliance has reached, the base has the payment with its next read.
- **A refused claim is no error to keep on the screen.** The server counts, so it can know more or less than the last answer. When the result comes, the part has been read again, so draw what it says now. A claim in the last moment can come too late and give `EVENT_CLOSED`. Then the server has paid the reward by itself, and the base has it already.

### The ranking of an event

Who has the most points, with the names to show and the player among them:

```gdscript
if not Client.events.is_ranking_known(event):
	show_loading()
for place in Client.events.ranking(event):   # the best first
	add_row(place.rank, place.name, place.avatar, place.alliance_tag, place.points, place.is_own)

var own := Client.events.own_place(event)    # null without points
if own:
	show_own_row(own.rank, own.points)

more_button.visible = Client.events.has_more_places(event)
var result := await Client.events.more_places(event)   # up to 50 more

show_as_final(Client.events.is_ranking_final(event))
```

- **Ask while the player looks at it.** Then it is read again every half minute, and right after what the player does. `Client.events.changed` tells of a newer list and of every name. Nothing is read while nobody asks.
- **Names come after the places.** The server's list has only ids, so the client reads the profile of everybody in it, ten in a second at most, for all rankings together. `name` and what goes with it are empty until then, so draw such a row without them. A name can be up to five minutes old, but the player's own is up to date after every order that changes it. A screen that only asks `own_place()` reads no names of others.
- **It counts what the server has saved,** and that happens with a player's orders. A build that ends counts for `event.points` at once, but for the ranking only with the next order of its player, or when the ranking becomes final. So `event.points` can be ahead of `own_place()`, and somebody who is away can be missing for a while.
- **After the end it goes on.** Until the server has counted everybody, the ranking can still change. That takes about a minute, or as long as the content pack says. `is_ranking_final()` becomes true within half a minute after it, while somebody asks. Say "final" only then. A final ranking is never read again. Before that, a new pack of the server can move the moment.
- **It outlives its event.** Keep the `FourXEvent` to show the result when it is gone from `all()`. Only its `id` is needed. So to show it after a restart of the game, too, store the id, and set it on a `FourXEvent.new()`. The server tells of a ranking for 30 days, unless its operator chose another time. After that it is empty and final, and `more_places()` gives nothing more.
- **It has the players of one world,** the one that the player's base belongs to. Every world has a ranking, a first place and prizes of its own.
- **With as many points, whoever had them first comes first.** So the server gives no two players the same `rank`.
- **More places are for the player to ask for.** They stay in the list until the player signs out, and all of it is read again together, 50 with each request. The new list takes the place of the old one in one step, and nobody is in it twice. Somebody who scores between two of these requests can be missing until the next time, and then a `rank` is left out. When somebody loses points in between, after a refund, one can be there twice for as long.

### Prizes

A place in the final ranking can win something. That waits until the player collects it, so that they can make room in their stores first:

```gdscript
Client.prizes.changed.connect(redraw)

show_badge(Client.prizes.waiting())          # how many can be claimed now

for prize in Client.prizes.all():            # the newest first
	if prize.kind == FourXPrize.EVENT_PLACE and prize.details.rank != null:
		add_title("Place %d in %s" % [prize.details.rank, NAMES[prize.details.templateId]])
	else:
		add_title("A prize")                     # for an alliance's place, or of a newer engine
	add_reward(prize.reward)
	add_countdown(Client.prizes.time_to_claim(prize))   # INF when it waits for good
	if not prize.overflow.is_empty():
		add_warning(prize.overflow)              # {"wood": 50}: no room for these
	add_claim_button(prize.id)

var claim := await Client.prizes.claim(prize_id)
if claim.ok:
	show_reward(claim.reward)                  # what the base really got
```

- **What finds no room is lost** when the player claims, and nothing before that. `overflow` says how much that would be at this moment. It is right after every order that changes the stores, and goes along while they fill up. So let the screen warn, or ask the player to confirm. Items and resources without a limit always fit. `overflow` is about one prize alone, so after one was claimed, the next may fit less well. Turn all claim buttons off until the result comes: then `overflow` of the others is right again, and the player can still be warned.
- **Nothing tells of a new prize.** While a screen asks, the client looks for one every half minute, and a prize of an event is there within about half a minute after its [ranking](#the-ranking-of-an-event) is final. After an order or any other read of the base it shows sooner. For a badge on the main screen, ask `waiting()` there. A game that never asks sends nothing.
- **It never changes,** whatever happens to the event or the content pack later.
- **It can have an end,** as the content pack says. Then it is gone at that moment, also without a connection. After a sleep, the first answer of the server brings the time up to date. The server pays nothing for it. No report tells of that, so show the time.
- **A refused claim** reads the prizes again, so draw what is there when the result comes. A claim in the last moment can be too late and give `UNKNOWN_PRIZE`. `PRIZE_ALREADY_CLAIMED` means that the base has it, for example after a second tap.
- **A kind the game doesn't know** has a reward like any other, and can be claimed. `details` has what the server wrote about it.
- **`all()` has 50 at most.** `waiting()` counts the others too, and they move up when one is claimed.
- **Nothing counts a claim,** no quest and no event, and it has no [report](#reports). So `claim.reward` is the one chance to show what came in.

## Reports

Things happen to a base while its player is away. The server writes each one down, and `reports` is the part for that inbox:

```gdscript
Client.reports.changed.connect(redraw)

for report in Client.reports.all():          # the newest first, 50 at most
	var date := Time.get_datetime_dict_from_unix_time(report.happened_ms / 1000)
	if report is FourXMarchReport:             # a march against a hostile army
		add_fight(date, report.outcome, report.losses, report.wounded, report.enemy_losses, report.reward)
	elif report.kind == FourXReport.PURCHASE:
		add_purchase(date, report.payload.offerId, report.reward)
	else:
		add_other(date, report.kind, report.payload)

Client.reports.find(report_id)               # null when it isn't there any more
```

Each report is new until the game says that the player has read it:

```gdscript
Client.reports.arrived.connect(func(report: FourXReport) -> void: show_hint(report.kind))

show_red_dot(Client.reports.unread_count())
show_as_new(not report.is_read)

await Client.reports.mark_read(report.id)
await Client.reports.mark_all_read()
```

- **What is reported.** Every march that is home, every purchase and daily reward, every VIP level that was reached and every reward claimed for one, what the server paid by itself for quests and events, [another tag](#another-name-or-tag) of the player's alliance, and [everybody who joins it](#joining-one). A quest that the player claimed has no report. What came of an order is there a moment after it, for a screen that keeps asking.
- **When.** `happened_ms` is the moment it happened, also when nobody looked for days. A march is reported when it is home, and not when it fights. Its report has the id of the march, so `find(march.id)` gives it a moment after `returned`.
- **`reward` is what the base really got,** for a march against a hostile army, a purchase, a quest, an event and the reward of a VIP level alike. What a full store has turned away isn't in it, so a resource can have 0. The report of a daily reward doesn't say what it gave.
- **`players` has everybody else who was in it,** with their name and picture of that moment. A march against a hostile army has nobody.
- **Some take the place of an older one,** so that nobody can fill the inbox by joining and leaving again and again. The next report about the same player joining, or about another tag of the same alliance, comes as a new one, with a new id, and the one before is gone from `all()`. Of each of these two kinds there are 10 at most, and the next one takes the place of the oldest. So `find()` can give null for such a report soon after it came, and `unread_count()` doesn't always go up with a new one.
- **A kind the game doesn't know.** The server has more kinds than this version, such as an attack by another player. They are in `all()` like any other, so have words for that case. `payload` has everything the server wrote about it, by the engine's names.
- **Keep asking while the inbox is on the screen.** The client reads it again after everything that it knows files a report, and once a minute for what others do. Without a question it reads nothing, and `changed` doesn't come.
- **A red dot on the main screen** asks `unread_count()` there, a few times a second. That is a question like any other: it sends one read a minute and one after each order, and `arrived` comes from these reads. A game that never asks for reports sends nothing for them, and hears of none.
- **`arrived` tells every new report once,** the oldest first, also after a sleep. What is there at the first look after signing in isn't told, but it counts in `unread_count()`. The player's own orders file reports too, so a game may want to show a hint only for some kinds.
- **`unread_count()` is 50 at most,** because the inbox has only the newest 50.
- **Marking shows at once,** before the server has answered, and holds until it has. When the server refuses, or half a minute goes by without an answer, `is_read` and `unread_count()` go back to what the server said last, and `changed` comes. That can take up to a minute when it was marked again in the meantime. What is read already isn't sent again. `changed` also comes when a mark is taken back, so mark when the player looks at the inbox, and not in answer to `changed`: a server that keeps refusing would be asked without end.
- **`mark_all_read()` is about what `all()` has now.** A report that came in just then, and that the player hasn't seen, stays new.
- **A march that has just come home** can be marked before its report is there: `mark_read(march.id)` right in `returned`, for a game that shows the fight itself. The report still comes with `arrived`, and is read already.
- **What you get is yours.** Changing it changes nothing in the client. So a report that a game holds keeps its `is_read`. Ask `find()` for the one of now.

## The profile

`profile` is the part for how other players see this one: a name, a picture, a frame and a motto. The [map](#the-map) shows them.

```gdscript
var profile := Client.profile

profile.changed.connect(redraw)
profile.name()                              # a new player has one like "Base-1a2b3c4d"
profile.avatar()                            # an id of the content pack; the art is yours
profile.frame()                             # "" for none
profile.motto()                             # "" for none

for avatar_id in profile.avatar_ids():      # the locked ones too
	add_picture(avatar_id, profile.is_avatar_unlocked(avatar_id))

await profile.set_avatar("veteran")
await profile.set_frame("")                 # takes it off
await profile.set_motto("For the hall")
```

These are free. An item unlocks a picture or a frame for good, without putting it on: `find_item()` has it as `avatar` or `frame`. `missing_for_item()` has `ALREADY_UNLOCKED` when there is nothing left to unlock. The client reads that the first time somebody asks for such an item or for the profile. Until then it leaves that to the server, and nothing is spent when that refuses. So a screen with such items listens to `profile.changed` too, not only to `base_changed`.

A new name costs something and needs the right to it, from the pack, a building, research, a role, a perk or a VIP level:

```gdscript
show_cost(profile.rename_cost())
for missing in profile.missing_for_rename(name_field.text):
	show_missing(missing)

var result := await profile.rename(name_field.text)
```

- **A name that stays the same** is free and always allowed. Spaces at the ends don't count.
- **Too short, too long or a character that can't be in a name** is all `INVALID_NAME`. `needed` and `available` say which.
- **Whether a name is taken or banned** only the server knows: `NAME_TAKEN` and `NAME_NOT_ALLOWED`. A name counts once in its world, whatever its capital letters.
- **The wait for the next name** is `RENAME_COOLDOWN`, with the seconds in `needed`. The server doesn't say when the player renamed last, so the client only knows it after a rename that it made itself since signing in, when it knew the name from before. Otherwise the server refuses with it.
- **A VIP level** can give the right too. When the pack has such a level, `RENAME_NOT_ALLOWED` isn't among what is missing until `vip.is_known()`. The server refuses with it.

When a change gives its result, the profile and the base are up to date, and the map is read again when somebody asks for it.

## The alliance

An alliance is a group of players who don't fight each other. `alliance` is the part for the one the player is in:

```gdscript
var alliance := Client.alliance

alliance.changed.connect(redraw)
var mine := alliance.mine()                 # null for a player in none
if mine:
	add_title(mine.name, mine.tag, mine.description)
	for member in mine.members:               # who has been in longest comes first
		add_member(member.name, member.avatar, member.is_own, member.base_id == mine.leader_id)

for missing in alliance.missing_for_founding("The Hall", "HALL"):
	show_missing(missing)                     # everything at once, the server's reason first

await alliance.found("The Hall", "HALL")    # free, and the player leads it
await alliance.leave()
```

The map colours allies with it, for every base and as often as it draws:

```gdscript
for base in Client.map.bases_in(area):
	draw_base(base.tiles, base.is_own, Client.alliance.is_ally(base.id), base.alliance_tag)
```

- **`is_ally()` is about the others.** It is false for the player's own base, which has `is_own`.
- **None or not known yet.** `mine()` is null for both, and `is_known()` tells them apart.
- **Names and tags.** Spaces at the ends of a name don't count, but a tag with one is refused. Each counts once in its world, whatever its capital letters. A tag has letters and digits of any script, and how many is up to the content pack. A pack without `allianceTag` has no tags: call `found("The Hall")` there, because it refuses any. A pack with it wants one for every alliance.
- **`INVALID_TAG`** is all of that. `needed` is how many characters the tag has and `available` the fewest or the most, and both are 0 for a character that can't be in one.
- **Taken or banned,** only the server knows: `NAME_TAKEN`, `TAG_TAKEN`, `NAME_NOT_ALLOWED` and `TAG_NOT_ALLOWED`.
- **The wait after leaving.** A pack can make players wait before they are in another alliance. That is `ALLIANCE_COOLDOWN`, with the seconds in `needed`. The server doesn't say until when, so the client only knows it after a `leave()` or `disband()` of its own that worked since signing in. After a restart, after one of these that ended with `NO_ANSWER`, and when somebody else sent the player away or ended the alliance, nothing is missing and the server refuses with it.
- **When the leader leaves,** the highest [rank](#ranks-and-titles) is next, and of several the member who has been in longest. The last one out ends the alliance, and its name and tag are free at once.
- **Others come and go.** With [live updates](#live-updates), that shows at once. While a screen asks, the client also reads the alliance again every 30 seconds, so without them a new member can take that long to show, and a new leader or a new name always can. `is_ally()` answers from the same, and the tags on the map from the map, which is read every 10 seconds.

When an order here gives its result, such as `found()`, `leave()` or `kick()`, the alliance is up to date, and the map is read again when somebody asks for it. So the tags on it are right a moment later.

### Joining one

A player asks to join, and the leader or a member of [the right rank](#ranks-and-titles) lets them in or not. This client can't list the alliances of the server yet, so a player gets the id from somebody who is in one, as `mine().id`:

```gdscript
var lookup := await alliance.look_up(alliance_id)    # any alliance, to see it before asking
if lookup.ok:
	show_alliance(lookup.alliance)                     # like mine(), and it doesn't change

for missing in alliance.missing_for_asking():
	show_missing(missing)

await alliance.ask_to_join(alliance_id)
if alliance.asked():                                 # the id of the alliance, "" for none
	show_waiting()
await alliance.cancel_request()
```

The other side sees who asks, by name and picture:

```gdscript
for request in alliance.requests():                  # oldest first
	add_request(request.base_id, request.name, request.avatar)

for missing in alliance.missing_for_approving():     # may the player do it, and is there room
	show_missing(missing)

await alliance.approve(base_id)
await alliance.reject(base_id)
```

- **One at a time.** Asking another alliance takes the first request back. Asking the same one again puts the player at the end of its list.
- **Let in or turned away.** Being let in shows at once with [live updates](#live-updates). Nobody tells of the other, so the client also looks every 10 seconds while a screen asks for `asked()` or `mine()`. When `asked()` is empty all of a sudden, `mine()` is there for a player who was let in, with the new allies. Otherwise they were turned away, or the alliance has ended: then `look_up()` gives `UNKNOWN_ALLIANCE`. Or it was closed and takes no requests any more: then a report of the kind `alliance.requestDropped`, with the `allianceId`, comes into the inbox within a minute, while a screen asks for reports. The map is read again when the alliance has changed, so the new tag is on it a moment later.
- **Every member gets a [report](#reports) when somebody joins,** the new one too. Its kind is `alliance.memberJoined`, and `payload` has the `allianceId`, the new member as `baseId`, and `joinedBy`: `request` for somebody who asked, which is all that this client can do so far. It has no name, and `players` is empty: `mine().members` has the name by `base_id`, as long as they are in the alliance. Whoever founds an alliance gets none, and nobody is told who leaves.
- **`requests()` is read only while you ask for it,** and then every 10 seconds. So ask while the player looks at the list. It is empty for a player in no alliance, and until the first answer: `are_requests_known()` tells that apart from nobody asking. Every member can see it.
- **The names come a moment after the list,** one by one, because the server's list has only ids. Until then `name` and `avatar` are empty, and `changed` tells of each. The client keeps them for 5 minutes, so a new name of somebody who still waits can take that long to show. After the phone slept it reads them again.
- **Who may decide.** The leader, and members whose rank lets them. `can("approveRequests")` tells it for both buttons, and `missing_for_approving()` also whether there is room: `ALLIANCE_FULL`, and `RANK_FULL` when the lowest rank, which new members get, has no seat left.
- **What only the server knows.** Asking: `UNKNOWN_ALLIANCE`, `WRONG_WORLD`, `ALLIANCE_CLOSED` for one that takes no requests, `REQUIREMENTS_NOT_MET` for one that wants more power than the base has, `BAD_REQUEST` for something that is no id, and the wait of a player who didn't leave with this client. Deciding: `UNKNOWN_REQUEST` when it is gone. A refusal ends no request.

### Leading one

The leader describes the alliance, sends members away, hands the lead over, or ends it all:

```gdscript
for missing in alliance.missing_for_describing(field.text):    # while the player writes
	show_missing(missing)
await alliance.set_description(field.text)

if alliance.missing_for_kicking(member.base_id).is_empty():
	await alliance.kick(member.base_id)              # of one in mine().members
await alliance.hand_over_to(member.base_id)          # the player stays as a member
await alliance.disband()                             # for everybody, at once and for good
```

- **Ask the player before `disband()`.** The server doesn't, and nothing brings the alliance back. Its name and tag are free at once, and the requests to join it are gone.
- **Who may do what.** Only the leader may describe the alliance, hand it over and end it: compare `mine().leader_id` with the member that has `is_own`, and show these buttons or not. Sending somebody away is different: a member can do that too, if their rank lets them, but only with those of a lower rank. So ask `missing_for_kicking()` for every member. It is empty where the button belongs. The client holds no order back, because what it knows can be half a minute old, and the server has the last word.
- **The description** is kept as it is, with its lines and spaces, and an empty one takes it away. It can have 500 characters, in every game, and most emojis count as two or more. Beyond that it is `DESCRIPTION_TOO_LONG`, with the length in `needed` and the most in `available`. The server doesn't look for banned words in it, and every player can read it.
- **`UNKNOWN_MEMBER`** means that somebody is no other member: they have left a moment before, or it is the player. To go, there is `leave()`.
- **Who was sent away** sees it at once with [live updates](#live-updates). Without them, it is when the client looks again, within 30 seconds while a screen asks for the alliance, or with their next order in it. `changed` comes, `mine()` is null, and the allies and the requests are gone. The map is read again, so the tag goes a moment later. It is the same for all others when the leader ends the alliance. The server says neither who did it nor why.
- **They wait like somebody who left,** and so does every member of an alliance that has ended, see above. After that, whoever was sent away can ask to join the same one again.

### Another name or tag

The leader, and members whose rank lets them, give the alliance another name, another tag or both:

```gdscript
var cost := alliance.identity_cost()                 # empty when it is free
rename_button.visible = alliance.can("editIdentity")

for missing in alliance.missing_for_identity(name_field.text, tag_field.text):
	show_missing(missing)
await alliance.change_identity(name_field.text, tag_field.text)
await alliance.change_identity("", "NEW")            # an empty one stays as it is
```

- **What stays the same is free** and needs no wait. The client only sends what is new, so a game can give both fields, also when the player has changed only one. Other capital letters are a change.
- **Keep the other field up to date.** Another member can change the name while this player writes a tag. So whenever `changed` comes, put what `mine()` has into a field that the player hasn't touched, or give `""` for it. An old name in it would be a change like any other, and take the new one back.
- **One price for both.** Whoever makes the change pays it, not the alliance. A pack without tags has neither a price nor a wait.
- **The rules for names and tags** are those for founding one, see above, with the same reasons. An alliance can't lose its tag. One from before the pack had tags has none until it gets its first here.
- **The wait for the next change** is `IDENTITY_COOLDOWN`, with the seconds in `needed`. It is for the whole alliance, whoever made the last change. The server doesn't say when that was, so the client only knows it after a change that the player made since signing in, with the alliance on the screen. Otherwise, such as after a change of another member, the server refuses with it. When two members make the same change within half a minute, the second one can see up to half a minute too much.
- **When the result comes,** the alliance and the base have it, and the map is read again when somebody asks for it. The other members see it within 30 seconds, and everybody sees the tag on the map within 10, while they look.
- **Every member gets a [report](#reports) about another tag,** the one who changed it too. Its kind is `alliance.tagChanged`, and `payload` has `oldTag`, which is null for the first one, `newTag` and `byBaseId`. The report about the next tag takes its place. Nobody is told of another name.

### Ranks and titles

A content pack can give an alliance ranks and titles. A rank lets a member do some of what otherwise only the leader can. A title is a post with few seats. Only the leader gives them:

```gdscript
for rank_id in alliance.rank_ids():                  # lowest first, empty for a pack without ranks
	add_rank(rank_id, alliance.find_rank(rank_id).cap)
for title_id in alliance.title_ids():
	add_title(title_id, alliance.find_title(title_id).seats)

for member in alliance.mine().members:
	draw_member(member.name, member.rank_id, member.title_id)

if alliance.can("approveRequests"):                  # whether the player may, by the engine's names
	show_requests()

for missing in alliance.missing_for_rank(base_id, "officer"):
	show_missing(missing)
await alliance.set_rank(base_id, "officer")
for missing in alliance.missing_for_title(base_id, "quartermaster"):
	show_missing(missing)
await alliance.set_title(base_id, "quartermaster")   # "" takes it away
```

- **What they are called** is the game's own text. The client only has their ids. After an update, the server can have one that the game has no name for yet, so have words for that case.
- **New members get the lowest rank** and no title, also those who come back.
- **An empty `rank_id`** is the leader's, who is above all ranks, so go by `mine().leader_id` to find them. It is also everybody's in a pack without ranks. And when an update adds ranks, the members from before have none until the leader gives them one. They count as the lowest rank and may do nothing. `find_rank("")` is null.
- **`can()`** takes `approveRequests`, `kick`, `postAnnouncements` and `editIdentity`. The leader can do everything, and a member what `find_rank()` has in `permissions`. Without ranks, only the leader can do any of it. It is false until the alliance is known. [Writing to everybody](#announcements) needs the third, and [another name or tag](#another-name-or-tag) the last one.
- **`RANK_FULL` and `TITLE_FULL`** have in `needed` how many members have it, and in `available` the most that can. A rank whose `cap` is `NO_CAP` has room for any number. Nothing is missing for what a member has already.
- **`RANK_TOO_LOW`** has in `id` the lowest rank that the title needs, its `min_rank_id`. Whoever gets a lower rank than that loses the title.
- **Another leader** has neither a rank nor a title. After `hand_over_to()`, the old one gets the rank that the new one had, without a title.
- **What they pay** is below, in [What a rank or a title pays](#what-a-rank-or-a-title-pays).
- **A member who was given one** sees it within 30 seconds while a screen asks for the alliance, and `changed` comes. The server tells nobody.

### What a rank or a title pays

A content pack can let a rank or a title pay whoever has it, again and again. The player claims what has come together:

```gdscript
var officer := alliance.find_rank("officer")          # and the same of find_title()
if officer.reward:                                    # null when it pays nothing
	show_pay(officer.reward, officer.reward_interval_seconds)

for payout in alliance.rewards():                     # what runs out first comes first
	add_payout(payout.rank_id, payout.title_id, payout.reward, alliance.time_to_claim(payout))

var claim := await alliance.claim_rewards()           # all of them
if claim.ok:
	show_gains(claim.reward)                            # what the base really got
```

- **It is there for a player in no alliance, too.** The members, the requests and the announcements are empty for them, but what was earned stays after leaving, after being sent away and after the end of the alliance. So show the button wherever `rewards()` isn't empty, and don't look at `mine()` for it.
- **One payout for every whole interval.** A rank and a title count for themselves. With another one the time starts anew, and what had begun is lost. The same one given again changes nothing. The leader has neither, and gets nothing.
- **Each waits for a time that the content pack sets,** and then it is lost. `time_to_claim()` says for how long still. At that moment it is gone from the list, also without a connection. `changed` doesn't tell of that, so keep asking while the list is on the screen.
- **When the next one comes, nobody says.** The server doesn't tell since when somebody has a rank. A game can say how often a rank pays, and not when. While a screen asks for `rewards()`, the client reads them every 30 seconds, so a new one can take that long to show. A sign on the main screen asks the same, a few times a second.
- **A claim takes all.** `claim.reward` is what came in: a full store takes less, and the rest is lost for good. So show what is waiting next to how full the store is. When nothing waits, the claim is ok and its reward is empty.
- **50 are listed at most,** those that run out first. More can be waiting behind them, and the claim takes those, too. When one of the 50 runs out, the next moves up with the next read. Until then there are fewer, so the number alone doesn't say whether more are waiting.
- **No report** in the inbox tells of a payout or a claim. The result of the claim is the only word about it.

### Build help

The members of an alliance can help each other to build faster. Whoever builds asks for it, and everybody else can help once:

```gdscript
for build in Client.builds():
	if alliance.missing_for_build_help(build).is_empty():
		show_ask_button(build)                             # calls await alliance.ask_for_help(build)

for request in alliance.build_help():                   # the player's own too, what ends first comes first
	add_request(request.name, request.building_id, request.level, request.help_count, alliance.most_helps())
	show_time(alliance.time_to_help(request))
	if alliance.missing_for_helping(request).is_empty():
		show_help_button(request)                           # calls await alliance.help(request)
```

- **The upgrade of the player ends sooner by itself.** Nobody tells the phone of a help, so the client looks: `time_left()`, `base_changed` and `build_finished` follow within half a minute, and each build is told once. The game has nothing to do for it. A help that ends an upgrade at once shows as late as any other.
- **What it saves.** `seconds_per_help()` is what the content pack says. It can be more, because buildings, researches and perks of the player who builds can add to it: see `build_help_bonus_seconds` of [what they give](#what-a-level-gives). Only the server knows that of another player, so don't promise a number to the one who helps. No help lets an upgrade end before the moment it is given.
- **Upgrades only.** Training, healing and research get no help.
- **`most_helps()`** is how many can help with one upgrade. It is 0 in a game without build help, and then all of this is empty and nothing is sent for it.
- **When a request ends.** With its upgrade, also when an item finishes it, and when its owner leaves the alliance or is sent away. In another alliance they can ask again for the same upgrade. The helps from before still count, and nobody can help with it twice.
- **What is read when.** `build_help()` is read every 10 seconds while a screen asks for it, or for one of the two `missing_...()`. Until `is_build_help_known()`, the client doesn't know what the player has asked for already. While nobody asks, the client reads the same list every 30 seconds for as long as an upgrade of the player's own waits for help, and no longer once it has got all it can. After signing in, it reads it once if something is being built, because the player can have asked before the game was closed.
- **`missing_for_helping()`** goes by the newest list and not by the request in your hand. Two members can help at the same moment, so the server may refuse with `BUILD_HELP_LIMIT_REACHED` all the same. The list is new after every refusal.
- **Helping costs nothing and gives nothing.** No report and no quest tells of it.

### Announcements

Whoever may do so writes to everybody in the alliance, and every member can read it:

```gdscript
for announcement in alliance.announcements():         # newest first
	add_announcement(announcement.author_name, announcement.posted_ms, announcement.text)

older_button.visible = alliance.has_older_announcements()
await alliance.older_announcements()                 # adds up to 20 to announcements()

for missing in alliance.missing_for_announcing(field.text):    # while the player writes
	show_missing(missing)
await alliance.announce(field.text)
```

- **Show the text in a `Label`.** It is plain text of another player. In a `RichTextLabel` with BBCode, one player could write into the screen of another: links, pictures, any size. Let long words wrap (`AUTOWRAP_WORD_SMART`), because 500 characters can come without a space.
- **Who may write.** The leader, and members whose rank has `postAnnouncements`. `can("postAnnouncements")` tells whether to show the field at all, and `missing_for_announcing()` has `NOT_PERMITTED` for everybody else.
- **The text** can have 500 characters and several lines. Spaces at its ends don't count, and with nothing else in it, it is `INVALID_ANNOUNCEMENT_TEXT`. An emoji is one character here, unlike in the description, and only those that are put together from several count as more. Beyond that it is `ANNOUNCEMENT_TOO_LONG`, with the length in `needed` and the most in `available`. The server doesn't look for banned words, and nobody can change or delete an announcement.
- **Once a minute,** whoever writes. `ANNOUNCEMENT_RATE_LIMITED` has the seconds that are left in `needed`. The client counts from the newest announcement that it has read. When somebody else has written since, nothing is missing and the server refuses with it. After that the client knows, and the seconds are right.
- **They are read only while you ask for them,** or for what is missing for one. So ask while the player looks at them, and a new one shows at once with [live updates](#live-updates), and within 10 seconds without them. In the minute after an announcement there can't be another, so the client doesn't look for one then. `are_announcements_known()` tells an empty list from one that isn't there yet.
- **The newest 20 come by themselves,** the older ones when you call `older_announcements()`. They stay in the list while new ones come. The server keeps the newest 50, and what it drops goes from the list too. Without any older ones, `has_older_announcements()` is false. When 20 or more came while nobody asked or without a connection, the list begins anew with the newest, because the client can't know what is in between.
- **Without a connection,** `older_announcements()` ends with `NO_ANSWER` after half a minute, and the list stays as it was. Call it again. Two calls at once wait for the same ones.
- **Who wrote it** has the name and picture of now, not of then. An author can have left the alliance or deleted their account, and what they wrote stays. Then the name comes a moment later, and `author_name` is empty until then, as for [those who ask to join](#joining-one).
- **A new member** sees those from before, too. Whoever leaves or is sent away sees none any more, and when an alliance ends, they are gone for good.

## Chat

Players talk with everybody in their world, and with everybody in their alliance:

```gdscript
var chat := Client.chat

chat.changed.connect(redraw)                         # the client has looked for new ones
chat.is_open(FourXChat.WORLD)                        # whether the game has this chat
for message in chat.messages(FourXChat.WORLD):       # the oldest first
	add_message(message.author_name, message.text)

older_button.visible = chat.has_older_messages(FourXChat.WORLD)
await chat.older_messages(FourXChat.WORLD)           # puts up to 50 before the others

for missing in chat.missing_for_posting(FourXChat.ALLIANCE, field.text):    # while the player writes
	show_missing(missing)
chat.time_to_post(FourXChat.ALLIANCE)                # seconds until the player may write again
await chat.post(FourXChat.ALLIANCE, field.text)
```

- **Which chats there are** says `chat.json` of the content pack, by the kinds `world` and `alliance`. Without the file, or without the kind in it, that chat is closed: `is_open()` is false, it is empty, nothing is read, and `post()` gives `NOT_ENABLED`. A [new pack](#a-new-pack-while-the-game-runs) can open and close one while the game runs, so ask again at `pack_changed`.
- **A chat is read only while you ask about it.** Ask a few times a second while the player looks at it, and what others write shows within 3 to 4 seconds. One that is hidden costs nothing, so don't ask about it. `is_known()` tells an empty chat from one that isn't there yet.
- **`changed` comes after every look,** also when nobody has written, and it is for both chats. Compare the `id` of the first and the last message with those on the screen before you draw the list again. Don't take `seq` for that: the chat of another alliance counts from 1 again.
- **Nothing is missing in the list,** nothing is in it twice, and it is in the order of `seq`, which counts up by one with every message. Go by that and not by `posted_ms`: with several servers, a later message can have an earlier moment.
- **The newest 50 come by themselves,** the older ones with `older_messages()`. The server keeps as many as the pack says in `keep`, and what it drops goes from the list, too, when new ones come. So the list never gets longer than that. After a long sleep, or a long time in which nobody asked, the server can have dropped what came right after the last message in the list. Then the list begins anew with the newest, and `older_messages()` has the rest.
- **Who wrote it** is in the message as it was then: `author_name`, `author_avatar`, `author_frame` and `author_tag`. `author_id` leads to the base as it is now. When an account is deleted, what it wrote stays, under a name like `Base-1a2b3c4d`. A message that the client has read before that keeps the name it had.
- **Show the name and the text in a `Label` each.** Both are plain text of another player, so never put them in a `RichTextLabel` with BBCode. They can also have characters that turn the direction of writing around for all that follows. In a `Label` of their own they can only do that to themselves. If you have to join them into one text, put `\u2068` before and `\u2069` after each of them.
- **The own message is in the list with the result,** together with what others wrote just before it. An answer that gets lost doesn't post it twice. Only after `NO_ANSWER` or `SERVER_BUSY` nobody can say whether it was posted. The list shows it once the connection is back, so let the player look before they send it again.
- **The text** can have several lines and as many characters as the pack says in `maxLength`, or 500. Spaces at its ends don't count. An emoji is one character, and only those that are put together from several count as more. Too long is `CHAT_TEXT_TOO_LONG`, with the length in `needed` and the most in `available`. A text in which nothing shows is `INVALID_CHAT_TEXT`. The server doesn't look for banned words, and nobody can change or delete a message.
- **The player waits after each message,** for as long as the pack says in `postIntervalSeconds`, or 5 seconds, and in each chat on its own. `time_to_post()` counts it down, and `missing_for_posting()` has `CHAT_RATE_LIMITED` with the seconds in `needed`. The client counts from the player's last message in the list. After a restart it finds that when it reads the chat. When so many others have written since that it isn't among the newest 50, the server refuses, and `time_to_post()` stays 0: the server says the moment only in words.
- **Writing can need something:** buildings, research or a VIP level, by `requires` of the pack. `missing_for_posting()` has one `CHAT_REQUIREMENTS_NOT_MET` for each, with the levels in `any_of`, or the VIP level in `needed`. Reading needs nothing.
- **The chat of the alliance** is that of the alliance the player is in now. A new member sees what was written before them. Whoever leaves or is sent away sees nothing of it any more, and in another alliance, the list is that of the new one. With [live updates](#live-updates), that shows within about a second. For a player in none it is empty, `is_known()` is true all the same, and `missing_for_posting()` has `NOT_IN_ALLIANCE`. That is how to tell it from a chat in which nobody has written.

## Deleting the account

Both app stores ask for it: a player who can make an account has to be able to delete it inside the game, without writing to anybody. `account` is the part for that:

```gdscript
var account := Client.account

account.changed.connect(redraw)
show_id(account.id())                       # what a player tells your support

if account.is_to_be_deleted():
	show_days_left(account.time_until_deletion())
	show_keep_button()                        # calls await account.keep()
elif account.is_known():
	show_delete_button()                      # asks first, then calls await account.delete()
```

The server doesn't do it at once. It waits for some days, 14 unless your server is set to something else (`ACCOUNT_DELETION_GRACE_DAYS`), so that a player who changes their mind can take it back. **Your server only deletes accounts when its maintenance runs,** and that is off unless you turn it on: set `PRUNE_INTERVAL_MINUTES`, or send `POST /maintenance/prune` regularly. The client is signed out right after `delete()`:

```gdscript
var result := await account.delete()
if result.ok:
	show_title_screen("Your account will be deleted in two weeks. Sign in before that to keep it.")
```

What a game has to show, in its own words:

- **A way to it** that is easy to find, such as in the settings, and your privacy page.
- **Before:** that the base and everything bought is lost, on every phone, and for how many days it can be taken back. The client can't tell that number, because it is a setting of your server. Let the player confirm it.
- **When they come back before that day:** how long it still is, and a button to keep the account. `sign_in()` leads to the base as before, and changes nothing about the deletion. The part reads the date when a screen asks, also after a restart. So ask right after signing in and again when `changed` comes, on the first screen and not only in the settings.
- **After that day:** `sign_in()` gives `ACCOUNT_DELETED`, every time, and never a new base. Say that the account is gone, and offer to start over. That is `sign_out()` and then `sign_in()`.

Besides:

- **It also works in an app that is [too old](#when-the-app-is-too-old).** `keep()` doesn't.
- **`sign_in()` is up to the player** after `delete()`. The client never signs in again by itself.
- **The first date stays** when a player asks again. `delete()` signs them out then, too.
- **The result of `delete()` is the news.** `session_ended` doesn't come on that phone, but on another one that was signed in it comes with the reason `deletion`. A lost answer changes nothing about it: the client asks again and learns that it worked. After `NO_ANSWER` it may still have worked, and then `session_ended` says so later.
- **Nothing is known while nobody is signed in,** as for every part. So the date shows after signing in again, not after `delete()`.
- **`time_until_deletion()` can be 0 for a while.** The server deletes accounts when its maintenance runs. Until it has, `keep()` still works. After that every order gives `ACCOUNT_DELETED`, and `session_ended` comes with it.
- **`ACCOUNT_DELETED` also comes from a server that has lost its players,** such as one for development that was started anew. From here the two look the same.

## What it doesn't do yet

- Say that an app will soon be too old, before the server refuses it.
- Find an alliance without its id, or invite somebody.
- Show the power of a base or an alliance, or say how much an alliance wants from those who join.
- Say how many messages of a [chat](#chat) are new and mark them as read, or let two players write to each other.
- Claim a single payout of a rank or a title, or say when the next one comes.
- Hear of anything but the alliance, such as a new message in a [chat](#chat), by [live updates](#live-updates), or use them in a browser. The client goes on asking as often while they work.
- Count the troops of allies in the garrison, or tell of an attack on the base.
- Everything else the engine has: attacks on other bases, rallies and so on. An order the client doesn't know can't be given through it.
- Send units to anything but a hostile army or a node, or show the map of another world. A march of another kind, sent with something else than this client, takes up its place in `limit()` but isn't in `all()`. So do units that help an ally.
- Tell how a fight would go before the units leave, or what a full store has turned away.
- Tell what a rally gets for beating an army. The content pack has `rallyReward` for that.
- Tell how a march went that the server forgot before the client could read it. The server keeps the last five that came home, and drops the oldest when a new one leaves. `arrived` and `returned` still come, with an empty `outcome`. `gathered` only comes when the client has seen the march at its node, and with an empty `reward`. Its [report](#reports) has it.
- Say what the base has in all from its buildings, research, role, perks and VIP level, such as how strong its units are or how fast they gather. The server counts it. Queues, marches, what they can carry and the room in the hospital are the exceptions. The client only says [what each of them gives](#what-a-level-gives).
- Show or claim what an alliance reaches in a timed event, show the ranking of alliances, of worlds or of the players of another world, or say what a place in a ranking wins before the prize is there.
- Claim all prizes at once.
- Sign out on every phone without deleting anything, or tell Apple that an account made with Sign in with Apple is gone. There are only guests so far.
- Buy with real money.
- Keep the player's secret safe enough for a released game, or take the player along to a new phone. See [installing](installing.md#in-the-game).
- Debt after a refunded purchase. The server pays it from what comes in, so until it is paid the client counts up too early. The next read of the base puts that right.
- A perk that was used again or replaced by an order that ended with `NO_ANSWER` or `SERVER_BUSY`. Until the base is read again, the client goes by the old perk, and tells its end when that comes first. It also tells it when the new one is over by the time of that read.
- A job or perk whose order ended with `NO_ANSWER` or `SERVER_BUSY` and that was over before the base was read again isn't told. The base has its result.
