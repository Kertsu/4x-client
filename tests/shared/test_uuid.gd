extends GutTest

const Uuid := preload("res://addons/4x_client/shared/uuid.gd")


func test_has_the_form_the_engine_asks_for() -> void:
	var form := RegEx.create_from_string(
		"^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$"
	)
	for attempt: int in 50:
		var uuid := Uuid.random()
		assert_not_null(form.search(uuid), uuid)


func test_is_different_every_time() -> void:
	assert_ne(Uuid.random(), Uuid.random())
