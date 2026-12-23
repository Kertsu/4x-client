class_name FourXReports
extends FourXPart
## The inbox: what happened to the base, also while the player was away. It is
## [member FourXClient.reports].
##
## The server writes the reports. This part reads them again when somebody asks after an order,
## after a march came home, and once a new day or week of the game has started. Nothing tells about
## what others do, so while somebody asks, they are also read once a minute.

const KeptAnswer := preload("../part/kept_answer.gd")
const ReportList := preload("report_list.gd")

const PATH := "reports"

var _kept: KeptAnswer


## [param next_payment] says when the server pays for quests by itself. See `report_list.gd`.
func _init(keeper: PartKeeper, next_payment: Callable) -> void:
	super(keeper)
	keeper.follows_base = true
	_kept = keeper.keep(PATH, ReportList.of.bind(next_payment))


## The newest 50 reports, the newest first. The server doesn't show older ones any more.
func all() -> Array[FourXReport]:
	var found: Array[FourXReport] = []
	for report: FourXReport in _known():
		found.append(report.seen_by(_keeper.find_base().id))
	return found


## The report with this [member FourXReport.id]. Null when it isn't among [method all]. That of a
## march has the [member FourXMarch.id].
func find(report_id: String) -> FourXReport:
	for report: FourXReport in _known():
		if report.id == report_id:
			return report.seen_by(_keeper.find_base().id)

	return null


func _known() -> Array[FourXReport]:
	var list: ReportList = _kept.ask()
	return list.reports if list else ([] as Array[FourXReport])
