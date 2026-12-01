extends "res://tests/case.gd"
## The game's version is the project's setting, and "dev" when there is none.

const SETTING := "application/config/version"


func test_the_version_is_the_projects_setting() -> void:
	var kept: Variant = ProjectSettings.get_setting(SETTING, "")
	ok(str(kept) != "", "the project has a version")
	eq(GameVersion.text(), str(kept), "the version as the project has it")
	ProjectSettings.set_setting(SETTING, "1.2.3+abc1234.dirty")
	eq(GameVersion.text(), "1.2.3+abc1234.dirty", "a stamped version, whole")
	ProjectSettings.set_setting(SETTING, kept)


func test_no_version_is_dev() -> void:
	var kept: Variant = ProjectSettings.get_setting(SETTING, "")
	ProjectSettings.set_setting(SETTING, "")
	eq(GameVersion.text(), "dev", "an empty version")
	ProjectSettings.set_setting(SETTING, null)
	eq(GameVersion.text(), "dev", "no version at all")
	ProjectSettings.set_setting(SETTING, kept)
