class_name Wallet
extends RefCounted
## A player's money in CR (integer, never negative) with a booking log.
## Every change to the cash goes through [method book] and names a reason.

## Startgeld in bar.
const START_CASH := 200
const REASON_START := "start"
const REASON_TEST := "test"
## This many bookings stay in the log.
const MAX_ENTRIES := 50
## Upper limit per balance (cash or account).
const MAX_AMOUNT := 1_000_000_000

var cash: int = 0
var bank: int = 0
## Bookings, oldest first: {betrag, grund, bar, zeit}.
var entries: Array[Dictionary] = []


## Wallet of a new player with [constant START_CASH].
static func opening(game_seconds: float) -> Wallet:
	var wallet := Wallet.new()
	wallet.book(START_CASH, REASON_START, game_seconds)
	return wallet


## Books [param amount] onto the cash; false (and nothing happens) if the balance would become
## negative or too large, the amount is 0 or the reason is missing.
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


## true if [param amount] of pay fits into cash or account.
func has_room(amount: int) -> bool:
	return amount <= 0 or cash + amount <= MAX_AMOUNT or bank + amount <= MAX_AMOUNT


## Pays [param amount] in cash, or onto the account if the cash is full; false only if
## neither has room.
func pay_out(amount: int, reason: String, game_seconds: float) -> bool:
	if book(amount, reason, game_seconds):
		return true
	if amount <= 0 or reason.is_empty() or bank + amount > MAX_AMOUNT:
		return false
	bank += amount
	entries.append({"betrag": amount, "grund": reason, "bar": cash, "zeit": game_seconds})
	if entries.size() > MAX_ENTRIES:
		entries.pop_front()
	return true


## Takes [param from_cash] and [param from_bank] in one booking; false (and nothing happens) if
## either is not there.
func charge(from_cash: int, from_bank: int, reason: String, game_seconds: float) -> bool:
	if mini(from_cash, from_bank) < 0 or from_cash + from_bank == 0 or reason.is_empty():
		return false
	if from_cash > cash or from_bank > bank:
		return false
	cash -= from_cash
	bank -= from_bank
	var amount := -(from_cash + from_bank)
	entries.append({"betrag": amount, "grund": reason, "bar": cash, "zeit": game_seconds})
	if entries.size() > MAX_ENTRIES:
		entries.pop_front()
	return true


## Section `geld` in the state and save game.
func to_dict() -> Dictionary:
	return {"bar": cash, "konto": bank}


## Takes over the balance from a validated `geld` section; the log starts over.
func restore(money: Dictionary) -> void:
	cash = clampi(int(money.get("bar", 0)), 0, MAX_AMOUNT)
	bank = clampi(int(money.get("konto", 0)), 0, MAX_AMOUNT)
	entries.clear()
