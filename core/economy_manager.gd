extends Node

signal resources_changed(coins: int, fish: int, fame: int)

var coins: int = 300
var fish: int = 12
var fame: int = 10


func add_coins(amount: int) -> void:
	if amount <= 0:
		return
	coins += amount
	resources_changed.emit(coins, fish, fame)


func spend_coins(amount: int) -> bool:
	if amount < 0 or coins < amount:
		return false
	coins -= amount
	resources_changed.emit(coins, fish, fame)
	return true


func add_fish(amount: int) -> void:
	if amount <= 0:
		return
	fish += amount
	resources_changed.emit(coins, fish, fame)


func spend_fish(amount: int) -> bool:
	if amount < 0 or fish < amount:
		return false
	fish -= amount
	resources_changed.emit(coins, fish, fame)
	return true


func add_fame(amount: int) -> void:
	if amount <= 0:
		return
	fame += amount
	resources_changed.emit(coins, fish, fame)
