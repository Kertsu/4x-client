# Changelog

The top entry is the version in this folder.

## 0.1.0

The first version. Played through against 4x-engine at commit `c9319c3`.

- Sign in as a guest, continue the same base after a restart, and hear when the player continues on another phone. The secret that signs the player in is stored as plain text, so this version is for development only.
- Play by the server's content pack with `FourXServerPack`, also when it is newer than the game's: `sign_in()` reads what has changed and keeps it on the phone. `FourXPackFolder` takes the game's own as it is. On the fake server, `update_pack()` puts a newer one there.
- Hear with `pack_changed` that the server got a new content pack while the game runs. The client has read it by then, and every question is answered from it.
- Hear with `update_required` that the server takes no app as old as this one any more, and ask for it with `is_update_required()`. The player stays signed in for after the update, and can still delete their account. A game has to set its version in the project settings for that. On the fake server, `set_min_version()` asks for a newer app, and `client.app` says that a computer is a phone.
- Ask for resources, building levels, units, research levels, running jobs and time left, and for the cost of an upgrade, a training order or a research and everything that is missing for it.
- Ask what each level of a building, of a research and of VIP gives, before the player pays for it: what it makes and uses, room, units in one order, strength in fights and all else that the pack says. Roles and perks say it in the same way.
- Upgrade a building, train units and start research.
- Have several buildings of one kind: ask for, build and upgrade each in its own slot, and hear which one is finished.
- Ask for the items of the pack, what they do, how many the base has and what is missing for using one. Open crates of resources, and end builds, training and research sooner with speed-ups.
- Open items that give something by chance, up to 10,000 at once, and get what came up, how often, and what the base really got of it as the result of `use_item()`, also after a lost answer. On the fake server, decide what the next one gives with `decide_next_roll()`.
- Ask for the chances of what an item gives by chance with `client.drops`, in percent and with the rewards, and within how many more something good comes for sure. When the server doesn't tell the chances, it says why.
- Ask for the daily reward and the days in a row, and claim it with `client.daily_reward`.
- Ask for the quests, how far the player is and how many rewards wait, and claim them with `client.quests`. The base also has what the server pays by itself at the end of a day or a week.
- Ask for the map around the base with `client.map`: other players' bases, hostile armies with their reward, and places to gather from, for any area a camera shows.
- Ask for the roles of the pack, what they give and which one the player has, and choose one.
- Use perks, one at a time: ask which ones are running and for how long, what they give, and which one the next would end. The queues they give count until the moment they end.
- Ask for the offers of the store, what they cost and give, how many are left, when they begin, end and start over and what is missing for them, and buy them with `client.store`.
- Send units against the hostile armies on the map with `client.marches`, see where they are, call them back, and hear how the fight went and when they are home. The map says which armies only a rally can fight.
- Send units to the places on the map to gather there with `client.marches`: ask what an army can carry and about how much it has by now, call it back early, and hear when it leaves with its load and when that is in the base.
- Fight other players for these places: hear within half a minute that a march was driven off, or sooner when the map is on the screen, and whom a march lost for its place. On the fake server, let a neighbour come and fight with `add_march()`.
- Save line-ups for marches with `client.formations`, one for every march that may be out at once, and ask what of them is at home, to send that with `client.marches`.
- Let formations guard the base while the player is away, and ask who would defend it right now, with `client.formations`.
- Ask how many units of each kind lie wounded in the hospital and how many it holds. The report of a march says who of the fallen was only wounded.
- Heal the wounded, for a share of what training costs: ask what it costs and what is missing for it, who is being healed and for how long, and hear when they are well. Speed-ups end it sooner.
- Ask for the timed events with `client.events`: which ones come, run or are over and still pay, for how long, the player's points, what they have to reach first, and the tiers with their rewards.
- Ask for the ranking of an event with `client.events.ranking()`: who has the most points in the player's world, with their names, pictures and tags, the player's own place wherever it is, more places when the player wants them, and whether it is final. It can be asked for some weeks after the event. On the fake server, give others points with `set_event_points()`.
- Claim the rewards of an event, while it runs and for a while after it, and ask how many wait and for how long. What nobody claimed, the server pays by itself, and the base has it soon after, when the game has asked for the events since signing in.
- Collect what a place in the ranking of an event has won, with `client.prizes`: ask how many prizes wait, what they hold, until when, and what of it the stores have no room for right now, and claim them one by one. On the fake server, a final ranking gives them, and so does `add_prize()`.
- Ask for the player's name, picture, frame and motto with `client.profile`, what of it is unlocked and what a new name still needs, and change them. Items unlock more pictures and frames.
- Ask for the player's alliance and its members with `client.alliance`, who on the map is an ally, and what founding one still needs. Found one and leave it.
- Join an alliance: look one up by its id, ask to join, see whether the request still waits, and take it back. See who asks to join the player's, by name and picture, and let them in or turn them away.
- Lead an alliance: describe it, send members away, hand it over to one of them, or end it. Whoever was sent away sees it within half a minute.
- Hear at once who joined or left the alliance, that the player was let in or sent away, and of a new announcement, instead of within half a minute. The client keeps a WebSocket open for that while the player is in, and a game has nothing to do for it. Everything works without it, too: turn it off with `has_live_updates` of `FourXHttpConnection`, before `sign_in()`, for a server that has no live updates. A proxy in front of the server has to let it through, see `docs/installing.md`. The fake server has it as well.
- Give an alliance another name, another tag or both, as its leader or with a rank that may: ask what it costs and what is missing for it.
- Give the members of an alliance ranks and titles, when the content pack has them, and ask what is missing for one. Ask what the player may do there with `can()`, and whom they may send away.
- Ask what a rank or a title of the alliance pays and how often, what of it waits and for how long, and claim it all. It stays after leaving.
- Help each other to build in the alliance: ask for help with an upgrade, see who wants some and for how long still, and help. An upgrade that others helped with shows its new end by itself.
- See nothing any more of what the content pack has `retired`, unless the base has some of it: `building_ids()` and the other lists leave it out, and `missing_for_upgrade()` and the like say `RETIRED`. What a player has of it goes on. Where one of several levels is enough, `any_of` names only those that can still be reached.
- See a quest with an `availableFrom` as soon as that moment has come, and one that was retired for as long as it has a step to claim.
- Write to everybody in the alliance, when the player's rank allows it, and read what others wrote, with who and when. Ask first whether the text is fine and when the alliance can write again.
- Talk with everybody in the world, and with the alliance, with `client.chat`: read what others write within a few seconds, page back to older messages, and write. Ask first whether the text is fine, what the base still needs and how long the player waits. On the fake server, let others write with `add_chat_message()`.
- Ask for the reports of what happened to the base, also while the player was away, with `client.reports`: how a march went and what it really brought, purchases, daily rewards, what the server paid by itself and who joined the alliance.
- Ask how many of these reports are new, hear once of each that arrives, and mark one or all of them as read.
- Ask for the player's account with `client.account`: its id for the support, and how long it is until it is deleted. Delete it, and take that back until the day has come. After that, signing in gives `ACCOUNT_DELETED` until the game starts over.
- Listen for finished jobs, perks that ended, a changed base, and the connection going away and coming back.
- Ask for the player's VIP level, their points and what the next level needs with `client.vip`, and hear once when a level was reached. Purchases, the daily reward and items give points, and offers and queues that come with a level are there at once.
- Ask what the player's VIP level gives every day and whether it waits, and claim it. The report of it says what came in.
- Run on a fake server inside the game, in any state you want to see, with one player or several side by side who see each other on the map.
