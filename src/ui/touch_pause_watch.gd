extends Node
## Hides the touch controls (its parent) while the game is paused.

func _process(_delta: float) -> void:
	var tc := get_parent()
	var want := bool(tc.get("_touch_on")) and not get_tree().paused
	if tc.visible != want:
		tc.visible = want
