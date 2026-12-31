class_name ModelForms
extends RefCounted
## Models the map editor shows as one card per form with a row of versions beside it
## ([TreeStyleRow]): trees with their colours ([BlockTrees]) and video boards with their motifs
## ([ScreenBoards]). The form is "" for all other models.


static func form_of(key: String) -> String:
	return ScreenBoards.form_of(key) if ScreenBoards.is_board(key) else BlockTrees.form_of(key)


static func first_of(form: String) -> String:
	return versions(form)[0] if ScreenBoards.is_board(form) else BlockTrees.first_of(form)


static func versions(form: String) -> Array[String]:
	return ScreenBoards.versions(form) if ScreenBoards.is_board(form) else BlockTrees.versions(form)


## Card name of [param form]; "" if the file name serves.
static func name_of(form: String) -> String:
	if ScreenBoards.is_board(form):
		return ScreenBoards.FORMS.get(form.trim_prefix(ScreenBoards.GROUP), "")
	return str(BlockTrees.NAMES.get(form, ""))


static func version_label(key: String) -> String:
	if ScreenBoards.is_board(key):
		return ScreenBoards.motifs(key).get(ScreenBoards.motif_of(key), "")
	return str(BlockTrees.STYLES.get(BlockTrees.style_of(key), ""))


## What the version row is called.
static func caption(form: String) -> String:
	return "Motiv" if ScreenBoards.is_board(form) else "Version"
