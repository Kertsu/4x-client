extends GutTest

const Secret := preload("res://addons/4x_client/shared/secret.gd")


## The engine takes no other spelling, and no secret that looks as if someone made it up.
func test_makes_secrets_the_way_the_engine_wants_them() -> void:
	var form := RegEx.create_from_string("^[A-Za-z0-9_-]{43}$")
	var known: Array[String] = []
	for attempt: int in 200:
		var secret := Secret.random()
		assert_not_null(form.search(secret), secret)
		assert_does_not_have(known, secret)
		known.append(secret)

		var base64 := secret.replace("-", "+").replace("_", "/") + "="
		assert_eq(Marshalls.base64_to_raw(base64).size(), 32)
