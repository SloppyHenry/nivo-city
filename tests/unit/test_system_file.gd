extends "res://tests/test_case.gd"
## Files of the Linux kernel, whose size is not the one they report.

const VENDOR := "/sys/devices/virtual/dmi/id/sys_vendor"
const STAT := "/proc/self/stat"


## The vendor file claims 4096 bytes: nothing of what was in the memory before may follow.
func test_only_the_line_is_read() -> void:
	if not FileAccess.file_exists(VENDOR):
		return
	var before := PackedByteArray()
	before.resize(4097)
	before.fill(0xDA)
	before.clear()
	var vendor := SystemFile.line(VENDOR)
	assert_true(vendor.length() < 200, "%d Zeichen" % vendor.length())
	assert_false(vendor.contains("\uFFFD"), vendor)


## This one claims to be empty, which left the server without its processor load.
func test_a_file_without_a_size_is_read() -> void:
	if FileAccess.file_exists(STAT):
		assert_eq(SystemFile.line(STAT).get_slice(" ", 0), str(OS.get_process_id()))


func test_no_file_is_no_text() -> void:
	assert_eq(SystemFile.line("/no/such/file"), "")
