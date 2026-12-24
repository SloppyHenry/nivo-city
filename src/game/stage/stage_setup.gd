class_name StageSetup
extends RefCounted
## Puts the desks for light and sound into the world: what they are set to ([StageLink]), the
## loudspeakers ([HallSound]) and working at one ([StagePlay]).


static func attach(world: Node, use: NightUse, show: LightShow, outside: NightMusic) -> void:
	if not ClassDB.class_exists(StageDesk.NATIVE):
		return
	var client := use.client
	var link := StageLink.new()
	link.venues = use.venues
	link.clock = func() -> float: return client.server_time.seconds
	client.taxi_answered.connect(link.take)
	show.desk = link.light
	var sound := HallSound.new()
	sound.name = "Saalklang"
	sound.link = link
	sound.outside = outside
	sound.radio = func() -> RadioPlayer:
		return world.get_node_or_null("Hud/RadioPlayer") as RadioPlayer
	world.add_child(sound)
	var play := StagePlay.new()
	play.name = "Pult"
	play.link = link
	play.use = use
	play.show = show
	world.add_child(play)
	world.get_node("Hud").add_child(play.card)
	client.rejected.connect(play.refuse)
