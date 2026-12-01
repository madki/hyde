class_name GameVersion
extends RefCounted
## The game's version: the project's setting, which an export stamps with the commit it was built from.


## The version, or "dev" when the project has none.
static func text() -> String:
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	return version if version != "" else "dev"
