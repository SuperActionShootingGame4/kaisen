extends Reference

# The roguelike keys: hjkl for the straight steps, yubn for the diagonal ones; the keypad as well.
const STEP_KEYS = {KEY_K: Vector2.UP, KEY_J: Vector2.DOWN, KEY_H: Vector2.LEFT, KEY_L: Vector2.RIGHT,
	KEY_Y: Vector2(-1, -1), KEY_U: Vector2(1, -1), KEY_B: Vector2(-1, 1), KEY_N: Vector2(1, 1),
	KEY_KP_8: Vector2.UP, KEY_KP_2: Vector2.DOWN, KEY_KP_4: Vector2.LEFT, KEY_KP_6: Vector2.RIGHT,
	KEY_KP_7: Vector2(-1, -1), KEY_KP_9: Vector2(1, -1), KEY_KP_1: Vector2(-1, 1), KEY_KP_3: Vector2(1, 1)}
const LONG_PRESS_MS = 350
const NOWHERE = Vector2(-9999, -9999)
enum Action { NONE, RELEASE_KEY, MONOCHROME, CLOSE_CHAT, OPEN_CHAT, PRESS, RELEASE,
	EQUIPMENT, COMMAND, STEP, ATTACK, SKILL }


static func action(event: InputEvent, chat: bool, state: Dictionary, equipment: bool) -> int:
	if event is InputEventKey:
		if not event.pressed:
			return Action.RELEASE_KEY
		if not event.echo and event.scancode == KEY_F2:
			return Action.MONOCHROME
		if chat:
			return Action.CLOSE_CHAT if event.scancode == KEY_ESCAPE else Action.NONE
		if event.echo or state.empty() or state.finished:
			return Action.NONE
		var key = event.scancode
		if key == KEY_C:
			return Action.OPEN_CHAT
		if state.hp <= 0:
			return Action.NONE
		if key == KEY_E or (key == KEY_ESCAPE and equipment):
			return Action.EQUIPMENT
		if key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE]:
			return Action.COMMAND
		if not equipment:
			if STEP_KEYS.has(key):
				return Action.STEP
			if key == KEY_Z:
				return Action.ATTACK
			if key == KEY_X:
				return Action.SKILL
	elif not chat and event is InputEventMouseButton and event.button_index == BUTTON_LEFT:
		return Action.PRESS if event.pressed else Action.RELEASE
	return Action.NONE


static func button_at(actions: Array, pointer: Vector2) -> String:
	for button in actions:
		if button.bounds.has_point(pointer):
			return button.intent
	return ""


static func is_tap(pressed_at: int, now: int) -> bool:
	return pressed_at > 0 and now - pressed_at < LONG_PRESS_MS
