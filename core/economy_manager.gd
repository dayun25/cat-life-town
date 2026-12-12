extends Node

signal resources_changed(coins: int, fish: int, fame: int)
signal coins_received(amount: int, source: String)

var coins: int = 300
var fish: int = 12
var fame: int = 10


func add_coins(amount: int, source: String = "income") -> void:
	if amount <= 0:
		return
	coins += amount
	resources_changed.emit(coins, fish, fame)
	coins_received.emit(amount, source)


func spend_coins(amount: int) -> bool:
	if amount < 0 or coins < amount:
		return false
	coins -= amount
	resources_changed.emit(coins, fish, fame)
	return true


func add_fish(amount: int) -> int:
	return InventoryManager.add_item("fish_common", amount)


func spend_fish(amount: int) -> bool:
	return amount >= 0 and InventoryManager.consume_item("fish_common", amount)


func add_fame(amount: int) -> void:
	if amount <= 0:
		return
	fame += amount
	resources_changed.emit(coins, fish, fame)
