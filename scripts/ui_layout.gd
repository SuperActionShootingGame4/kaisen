extends Reference

# Shared landscape layout. Only the input method differs between devices.
const GAME_SIZE = Vector2(1016, 572)
const MENU_SIZE = Vector2(1136, 572)
const MENU_AREA = Rect2(48, 238, 1104, 536)
const RESULTS_AREA = Rect2(273, 218, 654, 483)


static func margins(area: Rect2, window_width: float, unit: float) -> Vector2:
	if area.size.x <= 0:
		return Vector2.ZERO
	return Vector2(area.position.x, max(0, window_width - area.end.x)) * unit


static func board_origin(screen: Vector2, safe: Vector2, size: Vector2) -> Vector2:
	return Vector2(safe.x + (screen.x - safe.x - safe.y - size.x) * 0.5, (screen.y - size.y) * 0.5).round()


static func menu_origin(screen: Vector2, results: bool) -> Vector2:
	var content = RESULTS_AREA if results else MENU_AREA
	return ((screen - content.size) * 0.5 - content.position).round()


static func status_bounds(board: Vector2, safe: Vector2, size: Vector2) -> Rect2:
	return Rect2(safe.x + 10, board.y, board.x - safe.x - 22, size.y)


static func controls_bounds(screen: Vector2, board: Vector2, safe: Vector2, size: Vector2) -> Rect2:
	var left = board.x + size.x + 12
	return Rect2(left, board.y, screen.x - safe.y - left - 10, size.y)
