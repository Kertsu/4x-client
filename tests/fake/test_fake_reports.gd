extends GutTest
## The inbox of the fake server on its own: the order, how many it shows, and that an id counts
## once.

const FakeReports := preload("res://addons/4x_client/fake/fake_reports.gd")

var reports: FakeReports


func before_each() -> void:
	reports = FakeReports.new()


func test_shows_the_newest_first() -> void:
	for at_ms: int in [2000, 1000, 3000]:
		reports.file("at %d" % at_ms, "some.kind", at_ms, {})
	assert_eq(_ids(), ["at 3000", "at 2000", "at 1000"])


## Letter by letter, as the engine's database sorts them: a 9 is after a 1, and small letters are
## after big ones.
func test_those_of_one_moment_are_sorted_by_their_ids() -> void:
	for time: int in 10:
		reports.file_purchase("deal", 1000, {})
	for id: String in ["sign-in:x", "Zebra", "purchase:a-b:1", "purchase:ab:1", "1a"]:
		reports.file(id, "some.kind", 1000, {})

	assert_eq(_ids().slice(0, 3), ["sign-in:x", "purchase:deal:9", "purchase:deal:8"])
	assert_eq(
		_ids().slice(-6),
		["purchase:deal:10", "purchase:deal:1", "purchase:ab:1", "purchase:a-b:1", "Zebra", "1a"]
	)


func test_filing_an_id_again_changes_nothing() -> void:
	reports.file("one", "some.kind", 1000, {"is": "first"})
	reports.file("one", "other.kind", 2000, {"is": "second"})
	assert_eq(_ids(), ["one"])
	assert_eq([_shown()[0]["type"]], ["some.kind"])
	assert_eq(reports.count(), 1)


func test_shows_no_more_than_fifty() -> void:
	for index: int in 51:
		reports.file("report %02d" % index, "some.kind", 1000 + index, {})
	assert_eq(_ids().size(), 50)
	assert_eq([_ids()[0], _ids()[-1]], ["report 50", "report 01"])
	assert_eq(reports.count(), 51)


func test_a_copy_goes_its_own_way() -> void:
	reports.file_purchase("deal", 1000, {})
	var copy := reports.copy()
	copy.file_purchase("deal", 2000, {})
	assert_eq(_ids(), ["purchase:deal:1"])
	reports.file_purchase("deal", 3000, {})
	assert_eq(_ids(), ["purchase:deal:2", "purchase:deal:1"])


func _shown() -> Array[Dictionary]:
	var listed: Array = reports.to_view()["reports"]
	var shown: Array[Dictionary] = []
	shown.assign(listed)
	return shown


func _ids() -> Array:
	return _shown().map(func(report: Dictionary) -> String: return report.id)
