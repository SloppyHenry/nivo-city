class_name AudioShutdown
extends RefCounted
## Räumt alle Klang-Spieler vor dem Beenden: gestoppte Spieler geben ihre
## internen Abspiel-Objekte frei, sonst melden Godots Exit-Warnungen.


## Stoppt alle [AudioStreamPlayer]-Nachkommen von [node] (rekursiv) und
## meldet die Zahl der gestoppten Spieler.
static func stop_all(node: Node) -> int:
	var count: int = 0
	for child: Node in node.get_children():
		if child is AudioStreamPlayer:
			(child as AudioStreamPlayer).stop()
			count += 1
		count += stop_all(child)
	return count
