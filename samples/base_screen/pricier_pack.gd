extends FourXPackFolder
## The pack of the sample as an operator would change it: guards cost more.

const UNITS := "units"

var _more_food: int


func _init(folder: String, more_food: int) -> void:
	super(folder)
	_more_food = more_food


func read_kind(kind: String, problems: Array[String]) -> Variant:
	var content: Variant = super(kind, problems)
	if kind == UNITS:
		content[0].trainCost.food += _more_food
	return content


func read_files() -> Dictionary[String, PackedByteArray]:
	var files := super()
	files[UNITS + ".json"] = JSON.stringify(read_kind(UNITS, [])).to_utf8_buffer()
	return files
