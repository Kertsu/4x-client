class_name FourXApp
extends RefCounted
## Which app this is. The server hears it with every request, and refuses one that is older than its
## content pack allows, see [signal FourXClient.update_required].
##
## A game needs none of this: the client says by itself what [method of_this_game] gives. Another
## one is for trying out what an old app gets, because a computer is never refused:
## [codeblock]
## client.app = FourXApp.new(FourXApp.ANDROID, "1.0.0")
## [/codeblock]

const AppVersion := preload("app_version.gd")

## The platforms that a pack can set an oldest version for.
const IOS := "ios"
const ANDROID := "android"
const WEB := "web"
## Everything else, such as a computer. The server takes any version of it.
const OTHER := "other"

const PLATFORMS: Dictionary[String, String] = {"iOS": IOS, "Android": ANDROID, "Web": WEB}

const VERSION_SETTING := "application/config/version"

## One of the constants here.
var platform: String
## Numbers with dots between them, such as [code]1.4.0[/code], at most 32 characters. What comes
## after a [code]+[/code] counts for nothing.
var version: String


func _init(app_platform: String, app_version: String) -> void:
	platform = app_platform
	version = app_version


## The platform that the game runs on, and the version in its project settings, under
## Application > Config.
static func of_this_game() -> FourXApp:
	var here: String = PLATFORMS.get(OS.get_name(), OTHER)
	var project_version := str(ProjectSettings.get_setting_with_override(VERSION_SETTING))
	return FourXApp.new(here, project_version.strip_edges())


## Whether the server can read [member version]. If not, it takes the app however old it is, as if
## it had said nothing.
func has_readable_version() -> bool:
	return AppVersion.read(version) != null
