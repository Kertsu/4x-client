extends GutTest
## What a game can list of a pack that has taken half of everything out.

const BaseState := preload("res://addons/4x_client/base/base_state.gd")
const BaseViews := preload("res://tests/support/base_views.gd")
const Catalog := preload("res://addons/4x_client/order/catalog.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")

const NOW_MS := BaseViews.AS_OF_MS

var pack: Pack


func before_each() -> void:
	pack = Pack.new(FourXPackFolder.new("res://tests/content_retired"))


func test_leaves_out_what_was_taken_out() -> void:
	assert_eq(_resources({}), ["food"])
	assert_eq(_buildings({"buildings": {"shrine": [0, 0]}}), ["hall", "camp", "tower"])
	assert_eq(_units({"units": {"knight": 0}, "wounded": {"knight": 0}}), ["guard"])
	assert_eq(_research({"research": {"lore": 0}}), ["tactics"])
	assert_eq(_items({"items": {"charm": 0}}), ["crate"])
	assert_eq(_roles({"role": "mason"}), ["mason"])


func test_a_resource_stays_while_there_is_something_about_it() -> void:
	var with_relics := ["food", "relics"]
	assert_eq(_resources({"resources": {"relics": BaseViews.resource(1, 50, 0)}}), with_relics)
	assert_eq(_resources({"resources": {"relics": BaseViews.resource(0, 50, 0)}}), ["food"])
	assert_eq(_resources({"resources": {"relics": BaseViews.resource(0, 50, 3)}}), with_relics)
	assert_eq(_resources({"resources": {"relics": BaseViews.resource(0, 50, -3)}}), ["food"])
	assert_eq(_resources({"debt": {"relics": 2.5}}), with_relics)
	assert_eq(_resources({"debt": {"relics": 0}}), ["food"])


func test_a_building_stays_while_one_is_built_or_being_built() -> void:
	var with_shrine := ["hall", "camp", "shrine", "tower"]
	assert_eq(_buildings({"buildings": {"shrine": [0, 1]}}), with_shrine)
	var build := {"buildQueue": [BaseViews.build("b", "shrine", 1, 10)]}
	assert_eq(_buildings(build), with_shrine)
	assert_eq(_buildings(build, 11), with_shrine, "it is built by then")


func test_a_unit_stays_wherever_it_is() -> void:
	var with_knight := ["guard", "knight"]
	assert_eq(_units({"units": {"knight": 1}}), with_knight)
	assert_eq(_units({"wounded": {"knight": 1}}), with_knight)
	var training := [BaseViews.training("t", "knight", 1, 10)]
	assert_eq(_units({"trainingQueue": training}), with_knight)
	assert_eq(_units({"trainingQueue": training}, 11), with_knight)
	assert_eq(_units({"healQueue": training}), with_knight)
	assert_eq(_units({"healQueue": training}, 11), with_knight)


## Also on a march that the client can't send, such as one against another player.
func test_a_unit_stays_while_it_marches() -> void:
	var march := BaseViews.march("m", "den", 5, 10)
	march["army"] = {"knight": 2}
	assert_eq(_units({"marches": [march]}), ["guard", "knight"])
	march["spawnId"] = null
	assert_eq(_units({"marches": [march]}), ["guard", "knight"])

	var home := BaseViews.march("m", "den", -10, -5, "defender")
	home["army"] = {"knight": 2}
	assert_eq(_units({"marches": [home]}), ["guard"], "nobody came back")


func test_a_research_stays_once_it_has_begun() -> void:
	assert_eq(_research({"research": {"lore": 1}}), ["tactics", "lore"])
	var job := {"researchQueue": [BaseViews.research("r", "lore", 1, 10)]}
	assert_eq(_research(job), ["tactics", "lore"])
	assert_eq(_research(job, 11), ["tactics", "lore"])


func test_an_item_stays_while_it_is_there_or_works() -> void:
	assert_eq(_items({"items": {"charm": 1}}), ["crate", "charm"])
	var perk := {"perks": [BaseViews.perk("charm", 0, 10)]}
	assert_eq(_items(perk), ["crate", "charm"])
	assert_eq(_items(perk, 11), ["crate"])


func test_a_role_stays_with_whoever_has_it() -> void:
	assert_eq(_roles({"role": "hermit"}), ["mason", "hermit"])


func _resources(view: Dictionary) -> Array[String]:
	return Catalog.resource_ids(pack, BaseViews.state(view), NOW_MS)


func _buildings(view: Dictionary, seconds: float = 0.0) -> Array[String]:
	return Catalog.building_ids(pack, BaseViews.state(view), _ms_after(seconds))


func _units(view: Dictionary, seconds: float = 0.0) -> Array[String]:
	return Catalog.unit_ids(pack, BaseViews.state(view), _ms_after(seconds))


func _research(view: Dictionary, seconds: float = 0.0) -> Array[String]:
	return Catalog.research_ids(pack, BaseViews.state(view), _ms_after(seconds))


func _items(view: Dictionary, seconds: float = 0.0) -> Array[String]:
	return Catalog.item_ids(pack, BaseViews.state(view), _ms_after(seconds))


func _roles(view: Dictionary) -> Array[String]:
	return Catalog.role_ids(pack, BaseViews.state(view))


func _ms_after(seconds: float) -> int:
	return NOW_MS + int(seconds * 1000)
