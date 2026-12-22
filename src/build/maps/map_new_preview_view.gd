class_name MapNewPreviewView
extends VBoxContainer
## Picture and facts of the map in the "Neue Karte" dialog. [method request] waits
## [constant DELAY] s for further changes, then draws [MapNewPreview] in a worker thread;
## a newer request makes an older result void, so the picture always fits the choice.

const DELAY := 0.2

## Returns the current choice {kind, size_km, seed} ([method MapNewDialog._choice]).
var wanted: Callable
## Last drawn choice (tests read it).
var shown: Dictionary = {}

var _image: TextureRect
var _info: Label
var _wait := -1.0
var _task := -1
var _job: Dictionary = {}
var _result: Dictionary = {}


func _ready() -> void:
	name = "Vorschau"
	add_theme_constant_override(&"separation", 3)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override(&"panel", NeonMenuStyle.card(4.0))
	add_child(frame)
	_image = TextureRect.new()
	_image.name = "Bild"
	_image.custom_minimum_size = Vector2(MapNewPreview.SIZE) * 0.75
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.add_child(_image)
	_info = Label.new()
	_info.name = "Info"
	_info.add_theme_font_size_override(&"font_size", MapNewDialog.FONT_SIZE)
	_info.add_theme_color_override(&"font_color", NeonPalette.UI_TEXT_DIM)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_info)


## Asks for a new picture of the current choice.
func request() -> void:
	_wait = DELAY
	if _info != null and shown.is_empty():
		_info.text = "Vorschau wird gezeichnet …"


func _process(delta: float) -> void:
	_poll()
	if _wait < 0.0 or _task >= 0:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = -1.0
		_start()


func _start() -> void:
	if not wanted.is_valid():
		return
	var c: Dictionary = wanted.call()
	if c == shown:
		return
	_job = c
	_result = {}
	_task = WorkerThreadPool.add_task(_render.bind(c))


func _render(c: Dictionary) -> void:
	_result = MapNewPreview.build(c["kind"] as StringName, int(c["size_km"]), int(c["seed"]))


func _poll() -> void:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if _result.is_empty():
		return
	shown = _job
	_image.texture = ImageTexture.create_from_image(_result["image"] as Image)
	_info.text = str(_result["info"])
	# The choice moved on while drawing: draw again.
	if wanted.is_valid() and wanted.call() != shown:
		_wait = 0.0


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
