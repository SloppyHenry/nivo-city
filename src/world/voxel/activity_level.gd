class_name ActivityLevel
extends RefCounted
## Aktivitätsstufen nach der Entfernung zur Kamera: nahe Figuren rechnen jeden
## Frame, mittlere nur jeder 4. Frame mit der vierfachen Framezeit, ferne
## rechnen gar nicht und sind unsichtbar.

## Volle Stufe: jede Framezeit, sichtbar.
const FULL: int = 0
## Grobe Stufe: nur jeder 4. Frame mit der vierfachen Framezeit.
const COARSE: int = 1
## Schlafende Stufe: kein Update, unsichtbar.
const SLEEP: int = 2
## Unterhalb dieser Entfernung ist die Stufe voll.
const NEAR_M: float = 160.0
## Unterhalb dieser Entfernung ist die Stufe grob, darüber schläft sie.
const MID_M: float = 360.0
## Grobe Stufen rechnen nur jeder 4. Frame.
const COARSE_EVERY: int = 4


## Die Stufe für [dist] Meter Entfernung zur Kamera.
static func level(dist: float) -> int:
	if dist < NEAR_M:
		return FULL
	if dist < MID_M:
		return COARSE
	return SLEEP


## Darf [p_level] in Frame [frame] arbeiten? Schlafende arbeiten nie.
static func updates(p_level: int, frame: int) -> bool:
	if p_level == SLEEP:
		return false
	return p_level == FULL or frame % COARSE_EVERY == 0


## Die Framezeit für [p_level]: grobe Stufen arbeiten mit dem Vierfachen.
static func scaled_delta(p_level: int, delta: float) -> float:
	if p_level == COARSE:
		return delta * COARSE_EVERY
	return delta
