extends GutTest

const AppVersion := preload("res://addons/4x_client/connection/app_version.gd")

## Every one is older than the next.
const FROM_OLD_TO_NEW: Array[String] = [
	"0",
	"0.0.1",
	"0.9",
	"1.4",
	"1.4.0.1",
	"1.9.9",
	"1.10.0",
	"2",
	"9.99999999999999999999",
	"9.100000000000000000000",
	"10",
]


func test_compares_number_by_number() -> void:
	for index: int in FROM_OLD_TO_NEW.size():
		for other: int in FROM_OLD_TO_NEW.size():
			var version := AppVersion.read(FROM_OLD_TO_NEW[index])
			var is_older := version.is_older_than(AppVersion.read(FROM_OLD_TO_NEW[other]))
			var both := "%s and %s" % [FROM_OLD_TO_NEW[index], FROM_OLD_TO_NEW[other]]
			assert_eq(is_older, index < other, both)


func test_the_same_version_can_be_written_in_several_ways() -> void:
	for same: String in ["1.4", "1.4.0", "1.4.0.0.0", "01.04", "1.4+321", "1.4.0+build.9-a"]:
		assert_false(AppVersion.read(same).is_older_than(AppVersion.read("1.4")), same)
		assert_false(AppVersion.read("1.4").is_older_than(AppVersion.read(same)), same)


func test_reads_what_the_engine_reads() -> void:
	assert_not_null(AppVersion.read("1.".repeat(15) + "12"), "32 characters")
	for wrong: String in [
		"",
		" ",
		" 1.4",
		"1.4\n",
		"v1.4",
		"1.4.0-beta",
		"1..4",
		"1.4.",
		".4",
		"1.4+",
		"1.4+a b",
		"1,4",
		"-1",
		"١.٤",
		"1.".repeat(16) + "1",
	]:
		assert_null(AppVersion.read(wrong), wrong)
