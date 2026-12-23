extends RefCounted
## One thing an order requires: a level, or several of which one is enough.

const JsonRecord := preload("../shared/json_record.gd")
const Requirement := preload("requirement.gd")

## Any one of these meets it. Most requirements have just one.
var any_of: Array[FourXLevelRequirement] = []


static func of(entry: JsonRecord) -> Requirement:
	var requirement := Requirement.new()
	var options: Array[JsonRecord] = [entry]
	if entry.has("anyOf"):
		options = entry.records("anyOf")

	for option: JsonRecord in options:
		var kind := FourXLevelRequirement.BUILDING
		var id_field := "buildingId"
		if option.has("researchId"):
			kind = FourXLevelRequirement.RESEARCH
			id_field = "researchId"
		requirement.any_of.append(
			FourXLevelRequirement.new(
				kind,
				option.text(id_field),
				option.whole_number("level"),
				option.whole_number("count", 1)
			)
		)

	return requirement


static func all_of(entries: Array[JsonRecord]) -> Array[Requirement]:
	var requirements: Array[Requirement] = []
	for entry: JsonRecord in entries:
		requirements.append(Requirement.of(entry))
	return requirements
