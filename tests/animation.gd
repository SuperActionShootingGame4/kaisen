extends SceneTree

const CELL = preload("res://scripts/ui_theme.gd").CELL
const Renderer = preload("res://scripts/board_renderer.gd")
const Anim = preload("res://scripts/actor_animation.gd")
const Catalog = preload("res://scripts/catalog.gd")


func _init():
	assert(CELL == 48)
	assert(Renderer.new()._actor_bounds(Renderer.CELL_CENTER) == Rect2(1, 1, 46, 46))
	var actor = {"id": 0, "motion": Catalog.MOTION_WALK, "hurt": 0, "facing": Vector2.RIGHT,
		"hp": 10, "from": Vector2.ZERO, "pos": Vector2.RIGHT, "ranged": false}
	var walk = Anim.player_pose(actor, 0, 2, 2, CELL, 0)
	assert(walk.frame == Anim.Pose.STEP_A and walk.offset == Vector2(-CELL, 0))
	actor.motion = Catalog.MOTION_ATTACK
	assert(Anim.player_pose(actor, 0.17, 2, 2, CELL, 0).strike)
	actor.hurt = 1
	assert(Anim.player_pose(actor, 0.4, 2, 2, CELL, 0).frame == Anim.Pose.HIT)
	assert(Anim.enemy_pose(actor, 0.1, {}, CELL).frame == 2)
	assert(Anim.enemy_pose(actor, 0, {Vector2.ZERO: true}, CELL).offset.x == -CELL)
	print("Animation OK")
	quit()
