extends "order_row.gd"
## An item, and the order to use some. A speed-up also has the running jobs to choose from, and a
## perk is used one at a time. One that gives something by chance tells what it was.

signal told(text: String)

const MOST_PER_ORDER := 10_000

var _item: FourXItem
var _count := SpinBox.new()
var _job_choice := OptionButton.new()
## The jobs to choose from, in the order of the list.
var _jobs: Array[FourXJob] = []


func _init(client: FourXClient, item_id: String) -> void:
	super(client, "Use")
	_item = client.find_item(item_id)

	_count.min_value = 1
	_count.max_value = MOST_PER_ORDER
	_count.value_changed.connect(redraw.unbind(1))
	_count.visible = _item.effect != FourXItem.PERK
	_job_choice.visible = _item.effect == FourXItem.SPEED_UP
	_job_choice.item_selected.connect(redraw.unbind(1))
	for control: Control in [_job_choice, _count]:
		_controls.add_child(control)
		_controls.move_child(control, _button.get_index())


func redraw() -> void:
	_list_jobs()
	_show_order(
		"%s, %d here" % [_item.id, _client.items_of(_item.id)],
		FourXCost.new({}, {}, 0),
		_client.missing_for_item(_item.id, _wanted(), _chosen_job())
	)
	_cost.text = Wording.effect(_client, _item, _wanted(), _chosen_job())
	_cost.show()


func _give_order() -> FourXResult:
	var opening := await _client.use_item(_item.id, _wanted(), _chosen_job())
	if not opening.entries.is_empty():
		told.emit(Wording.opening(opening))
	return opening


func _wanted() -> int:
	return int(_count.value)


## Null while nothing runs that the item is for, and once the job that was chosen has ended.
func _chosen_job() -> FourXJob:
	return _jobs[_job_choice.selected] if _job_choice.selected >= 0 else null


## Fills the list again when other jobs are running, and keeps the one the player chose. When that
## one has ended, none is chosen, so that a late tap doesn't speed up another job.
func _list_jobs() -> void:
	var running: Array[FourXJob] = []
	var jobs := _client.builds() as Array + _client.trainings() as Array
	if _client.healing():
		jobs.append(_client.healing())
	for job: FourXJob in jobs + _client.researches() as Array:
		if _item.works_on(job.queue()):
			running.append(job)
	if _ids_of(running) == _ids_of(_jobs):
		return

	var chosen := _chosen_job()
	var is_first_list := _jobs.is_empty()
	_jobs = running
	_job_choice.clear()
	for job: FourXJob in _jobs:
		_job_choice.add_item(Wording.job(job))
	if is_first_list:
		return

	_job_choice.select(-1)
	for index: int in _jobs.size():
		if chosen and _jobs[index].id == chosen.id:
			_job_choice.select(index)


func _ids_of(jobs: Array[FourXJob]) -> Array[String]:
	var ids: Array[String] = []
	for job: FourXJob in jobs:
		ids.append(job.id)
	return ids
