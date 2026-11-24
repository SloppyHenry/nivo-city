class_name BuildB6Context
extends RefCounted
## Übergabepaket für [BuildB6Wiring]: hält die Referenzen des Bau-Modus, ohne
## eine Funktion mit mehr als sechs Argumenten zu erzwingen.

var map: MapData
var scene: Node3D
var cam: BuildCamera
var sv: SubViewport
var layer: CanvasLayer
var dock: BuildDock
var history: BuildHistory
var maps: MapBuildBridge
var generated_count: int = 0
var play: Callable
var toggle_mode: Callable
var undo: Callable
var redo: Callable
var plan: Callable
var cancel_tool: Callable
