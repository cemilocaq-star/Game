extends "res://scripts/oxenwar_server_player.gd"
## A client-side predicted player for the online test: it runs the same movement code as the server
## (as the real player does) and has the `pitch` the network layer reads.

var pitch := 0.0


## The same entry point as the real player (player.gd), so a test applies the server's stamina like main.gd does.
func apply_server_stamina(value: float, exhausted: bool) -> void:
	stamina_model.apply_server(value, exhausted)
