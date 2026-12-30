class_name StaffTalk
extends Node
## Talking to people at their work ([StaffLife]): the use key next to somebody asks the server
## ([StaffDesk]) like G does for people in the street; [ResidentTalk] shows the answer.

const REACH := 1.9
const LOOK_EVERY := 0.1
const WAIT_S := 0.8
## People come before desks and chairs that are not much nearer than they are.
const FIRST := 0.45

var client: GameClient
var modes: PlayerModeSwitch
var life: StaffLife
var works: WorksUse
var night: NightUse
var _at := ""
var _far := INF
var _look := 0.0
var _wait := 0.0


static func attach(
	world: Node, p_client: GameClient, interiors: InteriorGame, p_modes: PlayerModeSwitch
) -> void:
	if not StaffPlan.available():
		return
	var people := StaffLife.new()
	people.name = "Belegschaft"
	people.streamer = interiors.streamer
	people.clock = func() -> float: return p_client.server_time.seconds
	world.get_node("PixelViewport/SubViewport/Scene3D").add_child(people)
	var out := StaffTalk.new()
	out.name = "DienstAnsprechen"
	out.client = p_client
	out.modes = p_modes
	out.life = people
	out.works = world.get_node_or_null("WorksUse") as WorksUse
	if out.works != null:
		out.works.person_far = out.distance
	out.night = world.get_node_or_null("NachtNutzen") as NightUse
	if out.night != null:
		var counter := out.night.counter_far
		out.night.counter_far = func() -> float: return minf(float(counter.call()), out.distance())
	world.add_child(out)
	world.get_node("Hud").add_child(ActionPrompt.use_key("DienstPrompt", out.verb))


## How near the person in reach counts against desks and chairs (m), INF without one.
func distance() -> float:
	return _far * FIRST


## What the use key does here, "" for nothing.
func verb() -> String:
	if _at.is_empty() or _wait > 0.0:
		return ""
	if works != null and works.distance() <= distance() or night != null and night.wants_key():
		return ""
	return "Talk" if english() else "Ansprechen"


static func english() -> bool:
	return TranslationServer.get_locale().to_lower().begins_with("en")


func _physics_process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK_EVERY
	_at = ""
	_far = INF
	if modes == null or modes.mode != PlayerModeSwitch.Mode.FUSS or modes.avatar == null:
		return
	if MouseCapture.blocked(get_tree()):
		return
	var best := life.nearest(modes.avatar.global_position, REACH)
	_at = str(best[0])
	_far = float(best[1])


func _unhandled_input(event: InputEvent) -> void:
	if verb().is_empty() or not event.is_action_pressed("interact"):
		return
	get_viewport().set_input_as_handled()
	press()


## Speaks to the person in reach.
func press() -> void:
	_wait = WAIT_S
	var who := _at
	life.talk(who, modes.avatar.global_position)
	client.request(
		func(id: int, player: String) -> Dictionary:
			var out := ResidentMessage.ask(id, player, who)
			out["sprache"] = "en" if english() else "de"
			return out
	)
