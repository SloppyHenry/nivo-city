class_name Wallet
extends RefCounted
## Geld eines Spielers in CR (Ganzzahl, nie negativ) mit Buchungsprotokoll.
## Jede Änderung des Bargelds geht über [method book] und nennt einen Grund.

## Startgeld in bar.
const START_CASH := 200
const REASON_START := "start"
const REASON_TEST := "test"
## So viele Buchungen bleiben im Protokoll.
const MAX_ENTRIES := 50
## Obergrenze je Stand (bar bzw. Konto).
const MAX_AMOUNT := 1_000_000_000

var cash: int = 0
var bank: int = 0
## Buchungen, älteste zuerst: {betrag, grund, bar, zeit}.
var entries: Array[Dictionary] = []


## Geldbörse eines neuen Spielers mit [constant START_CASH].
static func opening(game_seconds: float) -> Wallet:
	var wallet := Wallet.new()
	wallet.book(START_CASH, REASON_START, game_seconds)
	return wallet


## Bucht [param amount] aufs Bargeld; false (und nichts passiert), wenn der Stand negativ
## oder zu groß würde, der Betrag 0 ist oder der Grund fehlt.
func book(amount: int, reason: String, game_seconds: float) -> bool:
	if amount == 0 or reason.is_empty() or absi(amount) > MAX_AMOUNT:
		return false
	var after := cash + amount
	if after < 0 or after > MAX_AMOUNT:
		return false
	cash = after
	entries.append({"betrag": amount, "grund": reason, "bar": cash, "zeit": game_seconds})
	if entries.size() > MAX_ENTRIES:
		entries.pop_front()
	return true


## Abschnitt `geld` im Zustand und Spielstand.
func to_dict() -> Dictionary:
	return {"bar": cash, "konto": bank}


## Stand aus einem geprüften Abschnitt `geld` übernehmen; das Protokoll beginnt neu.
func restore(money: Dictionary) -> void:
	cash = clampi(int(money.get("bar", 0)), 0, MAX_AMOUNT)
	bank = clampi(int(money.get("konto", 0)), 0, MAX_AMOUNT)
	entries.clear()
