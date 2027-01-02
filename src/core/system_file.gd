class_name SystemFile
extends RefCounted
## Files the Linux kernel makes up on reading (`/sys`, `/proc`). They report a wrong size, 4096
## bytes or none at all, so reading them whole gives leftovers of the memory or nothing.


## The first line of [param path]; empty if it cannot be read.
static func line(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	return "" if file == null else file.get_line()
