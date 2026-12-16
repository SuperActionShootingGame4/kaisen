extends Reference

# Draws a player design (scripts/player_designs.gd) with scripts/enemy_model.gd: the same solid parts,
# camera and shading as the enemies, posed for each frame of the player's animation.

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


# Rows for every frame: frames[pose][view], views in EnemyModel.VIEW_ORDER.
static func render(design: Dictionary) -> Array:
	var frames = []
	for pose in POSES:
		var views = []
		for view in EnemyModel.VIEW_ORDER:
			views.append(EnemyModel.render(design, view, pose))
		frames.append(views)
	return frames
