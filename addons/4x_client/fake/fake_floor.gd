extends RefCounted
## The oldest app that the fake server takes on each platform, by the engine's rules.

const Answer := preload("../connection/answer.gd")
const AppVersion := preload("../connection/app_version.gd")
const Request := preload("../connection/request.gd")

const PLATFORMS: Array[String] = [FourXApp.IOS, FourXApp.ANDROID, FourXApp.WEB]

## What any app may ask for, however old. A `*` stands for one step of the path.
const FOR_ANY_APP: Array[String] = [
	"GET /content/manifest",
	"GET /content/files/*",
	"POST /auth/refresh",
	"POST /auth/logout",
	"POST /auth/sign-out-everywhere",
	"POST /accounts/me/deletion",
	"POST /bases/*/receipts",
]

## By platform, as somebody wrote it.
var _min_versions: Dictionary[String, String] = {}


## Takes what a pack says in place of all there was.
func read(min_versions: Dictionary[String, String], problems: Array[String]) -> void:
	_min_versions.clear()
	for platform: String in min_versions:
		var version := min_versions[platform]
		var problem := put(platform, version) if version else "%s has none" % platform
		if problem:
			problems.append("minClientVersion: %s" % problem)


## An empty `version` lets every app in. Gives what is wrong, or an empty text.
func put(platform: String, version: String) -> String:
	if platform not in PLATFORMS:
		return "there is no platform %s" % platform
	if not version:
		_min_versions.erase(platform)
		return ""
	if not AppVersion.read(version):
		return '"%s" is no version' % version

	_min_versions[platform] = version
	return ""


## Null for an app that is new enough, or that doesn't say what it is.
func find_refusal(request: Request) -> Answer:
	if not request.app or _is_for_any_app(request):
		return null
	var platform := request.app.platform.to_lower()
	var version := AppVersion.read(request.app.version)
	if platform not in _min_versions or not version:
		return null
	var min_version := _min_versions[platform]
	if not version.is_older_than(AppVersion.read(min_version)):
		return null

	var refusal := {
		"error": Answer.CLIENT_UPDATE_REQUIRED,
		"message": "this game needs %s app version %s or later" % [platform, min_version],
		"platform": platform,
		"minVersion": min_version,
	}
	return Answer.of(Answer.UPGRADE_REQUIRED, JSON.stringify(refusal))


func _is_for_any_app(request: Request) -> bool:
	var route := "%s %s" % [request.method, request.path]
	return FOR_ANY_APP.any(
		func(open: String) -> bool: return route.match(open) and route.count("/") == open.count("/")
	)
