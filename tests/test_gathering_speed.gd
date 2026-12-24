extends "support/client_test.gd"
## What a march has by now while the base gets levels that make the next ones faster. Such a level
## changes nothing for a march that is out.
##
## The way to the grove takes 2 seconds, and it gives two a second. Four guards carry 20, and 22
## with the VIP level of the daily reward. With a stable they would carry more, and faster.


func pack_folder() -> String:
	return "res://tests/content_with_nodes"


## The VIP level isn't in yet when the client hears of the march, and the stable is ready before the
## base is read again.
func test_waits_for_the_vip_level_and_not_for_the_next_base() -> void:
	server.set_units("guard", 4)
	await client.sign_in()
	await client.upgrade("stable")
	clock.advance(3.5)
	line.seconds_back = 0.2
	@warning_ignore("missing_await")
	client.daily_reward.claim()
	@warning_ignore("missing_await")
	client.marches.send_to_node("grove", {"guard": 4})
	clock.advance(8)
	assert_eq([client.level_of("stable"), client.vip.level()], [1, 1])
	var march := client.marches.all()[0]
	assert_eq(march.phase, FourXMarch.GATHERING)

	line.is_cut = true
	clock.advance(client.marches.time_left(march) - 1.0)
	assert_eq(client.marches.gathered_by(march), 20, "a second before it is full")
	clock.advance(30)
	assert_eq(client.marches.gathered_by(march), 22)
