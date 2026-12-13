class_name UIFocus
## Keyboard and gamepad focus for the menus. Every menu button can take
## focus; opening a panel puts it on the first thing worth pressing, so
## the d-pad and A (or arrows and Enter) work without touching a mouse.

## Focus the first visible, enabled button under `root`, or `preferred`
## when it can take it. Deferred: a panel built this frame has no size yet.
static func focus_first(root: Node, preferred: Control = null) -> void:
	if root == null or not root.is_inside_tree():
		return
	_grab.call_deferred(root, preferred)

static func _grab(root: Node, preferred: Control) -> void:
	if not is_instance_valid(root) or not root.is_inside_tree():
		return
	if preferred != null and is_instance_valid(preferred) and _usable(preferred):
		preferred.grab_focus()
		return
	var b := _find(root)
	if b != null:
		b.grab_focus()

## Is focus still somewhere inside `root`? (A rebuilt list frees the
## button that held it.)
static func has_focus_inside(root: Node) -> bool:
	if root == null or not root.is_inside_tree():
		return false
	var f := root.get_viewport().gui_get_focus_owner()
	return f != null and root.is_ancestor_of(f) and f.is_visible_in_tree()

static func release(root: Node) -> void:
	if root != null and root.is_inside_tree():
		var f := root.get_viewport().gui_get_focus_owner()
		if f != null and root.is_ancestor_of(f):
			f.release_focus()

static func _usable(c: Control) -> bool:
	if not c.is_visible_in_tree() or c.focus_mode == Control.FOCUS_NONE:
		return false
	return not (c is BaseButton and (c as BaseButton).disabled)

static func _find(n: Node) -> Control:
	for child in n.get_children():
		if child is BaseButton and _usable(child as Control):
			return child as Control
		var hit := _find(child)
		if hit != null:
			return hit
	return null
