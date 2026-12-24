extends "../support/client_test.gd"
## Deleting an account on the fake server, and what stays there of a player who is gone.

const SECONDS_PER_DAY := 24 * 3600

var other: OtherPlayer


func before_each() -> void:
	super()
	other = add_player(server)


func test_the_days_can_be_skipped() -> void:
	await client.sign_in()
	await client.account.delete()
	server.skip(13 * SECONDS_PER_DAY)
	assert_true((await client.sign_in()).ok)
	server.skip(2 * SECONDS_PER_DAY)

	assert_eq((await client.upgrade("barracks")).reason, FourXResult.ACCOUNT_DELETED)


## The days also pass by themselves.
func test_the_day_comes_without_a_skip() -> void:
	await client.sign_in()
	await client.account.delete()
	server.skip(14 * SECONDS_PER_DAY - 60)
	assert_true((await client.sign_in()).ok)
	clock.advance(70)

	assert_eq((await client.upgrade("barracks")).reason, FourXResult.ACCOUNT_DELETED)


func test_can_refuse_both_orders() -> void:
	await client.sign_in()
	server.refuse_next_order("A_NEW_CODE")
	assert_eq((await client.account.delete()).reason, "A_NEW_CODE")
	assert_true(client.is_signed_in())
	server.refuse_next_order("A_NEW_CODE")
	assert_eq((await client.account.keep()).reason, "A_NEW_CODE")
	assert_true((await client.upgrade("barracks")).ok)


func test_deletes_nobody_else() -> void:
	await client.sign_in()
	await other.client.sign_in()
	await client.account.delete()
	server.skip(15 * SECONDS_PER_DAY)

	assert_true((await other.client.upgrade("barracks")).ok)
	assert_eq(other.ended, [])


func test_the_base_stays_without_its_name_and_its_alliance() -> void:
	server.set_items("name-tag", 1)
	server.add_perk("herald", 60)
	await client.sign_in()
	assert_true((await client.profile.rename("Rex")).ok)
	await other.client.sign_in()
	var base_id := sessions.find_session("line").base_id
	var hall := server.add_alliance(base_id, "The Hall", "HALL")
	server.set_alliance(other.sessions.find_session("line").base_id, hall)
	server.set_profile(base_id, "second", "", "For the hall")
	await client.account.delete()
	server.skip(15 * SECONDS_PER_DAY)

	_look_at_the_map()
	var gone := _find_base(base_id)
	assert_eq(gone.motto, "")
	assert_string_starts_with(gone.name, "Base-")
	assert_eq(gone.avatar, "second")
	assert_eq(gone.alliance_tag, "")
	assert_eq(other.client.alliance.mine().members.size(), 1)


## With nobody else on the server, too.
func test_the_same_phone_is_a_new_player_afterwards() -> void:
	await client.sign_in()
	await client.upgrade("barracks")
	await client.account.delete()
	server.skip(15 * SECONDS_PER_DAY)
	assert_eq((await client.sign_in()).reason, FourXResult.ACCOUNT_DELETED)
	client.sign_out()
	assert_true((await client.sign_in()).ok)

	assert_eq(client.builds(), [])
	assert_eq(client.level_of("barracks"), 0)
	assert_eq(client.amount_of("wood"), 300)


## The calls don't act on somebody who is gone.
func test_the_next_new_player_can_be_prepared_after_the_last_one_is_gone() -> void:
	await client.sign_in()
	await client.account.delete()
	server.skip(15 * SECONDS_PER_DAY)
	server.set_amount("food", 640)
	client.sign_out()
	await client.sign_in()
	assert_eq(client.amount_of("food"), 640)


func _look_at_the_map() -> void:
	var everywhere := Rect2i(Vector2i.ZERO, other.client.map.size())
	other.client.map.is_known(everywhere)
	other.client.alliance.is_known()
	clock.advance(1)
	other.client.map.is_known(everywhere)
	clock.advance(5)


func _find_base(base_id: String) -> FourXMapBase:
	var everywhere := Rect2i(Vector2i.ZERO, other.client.map.size())
	for base: FourXMapBase in other.client.map.bases_in(everywhere):
		if base.id == base_id:
			return base
	return null
