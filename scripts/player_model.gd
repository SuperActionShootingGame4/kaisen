extends Reference

# Draws a player design (scripts/player_designs.gd) with scripts/enemy_model.gd: the same solid parts,
# lighting and shading as the enemies, with a lower camera to keep the face and feet visible.

const EnemyModel = preload("res://scripts/enemy_model.gd")

# One pose per animation frame, in the order of actor_animation.gd's Pose enum. Offsets are in pixels of the
# model (see EnemyModel.expand): [dz, dy] for arms and legs, +z is forward. The weapon is in the right hand.
const POSES = [
	# IDLE
	{},
	# STEP_A: left foot forward, right arm swings forward.
	{"bob": 0.3, "leg_l": [1.3, 0.5], "leg_r": [-1.1, 0.0], "arm_l": [-1.0, 0.2], "arm_r": [1.0, 0.2]},
	# STEP_B: right foot forward.
	{"bob": 0.3, "leg_l": [-1.1, 0.0], "leg_r": [1.3, 0.5], "arm_l": [1.0, 0.2], "arm_r": [-1.0, 0.2]},
	# WINDUP: the weapon arm draws back and up, the body leans back.
	{"lean": -0.8, "arm_r": [-2.0, 1.6], "arm_l": [0.8, 0.4], "leg_r": [-0.6, 0.0]},
	# STRIKE: the arm thrusts forward at shoulder height, the body leans in on the front foot.
	{"lean": 1.2, "bob": -0.3, "arm_r": [3.0, 2.0], "arm_l": [-0.8, 0.2], "leg_l": [1.2, 0.0], "leg_r": [-0.8, 0.0]},
	# FOLLOW_THROUGH: the arm comes down in front.
	{"lean": 0.8, "bob": -0.3, "arm_r": [2.4, -0.2], "leg_l": [0.8, 0.0]},
	# BREATHE: shoulders drop a little.
	{"bob": -0.5, "nod": -0.2},
	# TIRED: hunched forward, arms hanging.
	{"bob": -1.0, "lean": 1.0, "nod": -0.4, "arm_l": [0.6, -0.4], "arm_r": [0.6, -0.4]},
	# PANT: half way back up.
	{"bob": -0.5, "lean": 0.6, "nod": 0.2, "arm_l": [0.4, -0.2], "arm_r": [0.4, -0.2]},
	# HIT: knocked back, arms thrown up.
	{"bob": -0.3, "lean": -1.4, "nod": 0.3, "arm_l": [-0.8, 1.2], "arm_r": [-0.8, 1.2], "leg_l": [0.6, 0.0]}]


# Two heads from sole to crown. Fit clothing in the same space as the body part
# it follows. Keep the original design coordinates so hats, masks and eyes align.
const HEAD_HEIGHT = 6.45
const HEAD_CENTER = HEAD_HEIGHT * 1.5
const HEAD_SCALE = Vector3(1.56, HEAD_HEIGHT / 4.7, 1.36)
const BODY_SCALE = Vector3(1.17, HEAD_HEIGHT / 9.0, 1.16)


static func _height(y: float) -> float:
	# Long hair follows the back below the chin. Leave room for tall hats and spikes.
	if y < 8.95:
		return HEAD_HEIGHT + (y - 8.95) * BODY_SCALE.y
	if y > 13.65:
		return 2.0 * HEAD_HEIGHT + (y - 13.65) * 0.42
	return HEAD_CENTER + (y - 11.3) * HEAD_SCALE.y


static func player_parts(design: Dictionary, pose: Dictionary) -> Array:
	var parts = []
	for part in EnemyModel.expand(design):
		var c = part[1]
		var r = part[2]
		var anchor = part[4] if part.size() > 4 else ("head" if c[1] >= 9.0 else "body")
		var center = Vector3(c[0], c[1], c[2]) * BODY_SCALE
		var radius = Vector3(r[0], r[1], r[2]) * BODY_SCALE
		if anchor == "head":
			var top = _height(c[1] + r[1])
			var bottom = _height(c[1] - r[1])
			center = Vector3(c[0] * HEAD_SCALE.x, (top + bottom) * 0.5, c[2] * HEAD_SCALE.z)
			radius = Vector3(r[0] * HEAD_SCALE.x, (top - bottom) * 0.5, r[2] * HEAD_SCALE.z)
		elif anchor.begins_with("arm"):
			# Separate the sleeves from the cheeks and give the hands a round silhouette.
			center.x += sign(center.x) * 0.28
			if part[0] == "ball" and c[1] < 5.0:
				radius *= Vector3(1.14, 1.45, 1.14)
		elif anchor.begins_with("leg") and part[0] == "box":
			radius.y *= 1.24
			center.y = radius.y
		var shift = EnemyModel.pose_shift(pose, anchor)
		center += Vector3(0, shift.y * BODY_SCALE.y, shift.z)
		parts.append([part[0], [center.x, center.y, center.z], [radius.x, radius.y, radius.z], part[3]])
	return parts


# Rows for every frame: frames[pose][view], views in EnemyModel.VIEW_ORDER.
static func render(design: Dictionary) -> Array:
	var frames = []
	for pose in POSES:
		var model = {"parts": player_parts(design, pose), "elevation": 16.0}
		var views = []
		for view in EnemyModel.VIEW_ORDER:
			views.append(EnemyModel.render(model, view))
		frames.append(views)
	return frames
