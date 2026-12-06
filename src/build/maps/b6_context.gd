class_name BuildB6Context
extends RefCounted
## Handover package for [BuildB6Wiring]: holds the build mode references without
## forcing a function with more than six arguments.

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
