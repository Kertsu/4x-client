extends RefCounted
## What was written to the members of one alliance on the fake server, by the engine's rules.

const AnnouncingRules := preload("../alliance/announcing_rules.gd")
const FakeJoinRequests := preload("fake_join_requests.gd")
const IsoTime := preload("../shared/iso_time.gd")
const Uuid := preload("../shared/uuid.gd")

## How many the engine gives at a time.
const PAGE_SIZE := 20

## What the engine writes between the moment and the id where a page ends.
const IN_CURSOR := "/"

## Newest first.
var _posts: Array[Post] = []


class Post:
	extends RefCounted
	var id: String
	var author_id: String
	var text: String
	var posted_ms: int

	func _init(of_id: String, at_ms: int) -> void:
		id = of_id
		posted_ms = at_ms

	func is_newer_than(other: Post) -> bool:
		return id > other.id if posted_ms == other.posted_ms else posted_ms > other.posted_ms


## Where a page begins, or null for something that the engine doesn't take.
static func find_end(cursor: String) -> Post:
	var parts := cursor.split(IN_CURSOR)
	if parts.size() != 2 or not IsoTime.is_valid(parts[0]) or not FakeJoinRequests.is_id(parts[1]):
		return null
	return Post.new(parts[1], IsoTime.to_unix_ms(parts[0]))


func newest_ms() -> int:
	return AnnouncingRules.NEVER_MS if _posts.is_empty() else _posts[0].posted_ms


## Gives the id of the new one.
func add(author_id: String, text: String, now_ms: int, id: String = Uuid.random()) -> String:
	var post := Post.new(id, now_ms)
	post.author_id = author_id
	post.text = AnnouncingRules.trimmed(text)
	_posts.append(post)
	_posts.sort_custom(func(one: Post, other: Post) -> bool: return one.is_newer_than(other))
	_posts = _posts.slice(0, AnnouncingRules.MOST_KEPT)
	return post.id


## With the fields of the engine's answer. `end` is where the page before ended, or null for the
## newest.
func page_to_view(alliance_id: String, end: Post = null) -> Dictionary:
	var left := _posts.filter(func(post: Post) -> bool: return not end or end.is_newer_than(post))
	var page := left.slice(0, PAGE_SIZE)
	var next: Variant = null
	if left.size() > PAGE_SIZE:
		var last: Post = page[-1]
		next = IsoTime.from_unix_ms(last.posted_ms) + IN_CURSOR + last.id
	return {"announcements": page.map(_to_view.bind(alliance_id)), "next": next}


func newest_to_view(alliance_id: String) -> Dictionary:
	return _to_view(_posts[0], alliance_id)


func _to_view(post: Post, alliance_id: String) -> Dictionary:
	return {
		"id": post.id,
		"allianceId": alliance_id,
		"authorBaseId": post.author_id,
		"text": post.text,
		"postedAt": IsoTime.from_unix_ms(post.posted_ms),
	}
