extends Reference

const MatchGame = preload("res://scripts/match.gd")
# Player animation frames, the same for all eight facings (see scripts/player_model.gd).
enum Pose { IDLE, STEP_A, STEP_B, WINDUP, STRIKE, FOLLOW_THROUGH, BREATHE, TIRED, PANT, HIT }
const PLAYER_ATTACK_SECONDS = 0.34
const WALK_MOTION_SECONDS = 0.28
const ATTACK_MOTION_SECONDS = 0.24
const FLASH_SECONDS = 0.16


static func player_pose(actor: Dictionary, elapsed: float, scale: int, turn: int, cell: int, now: int) -> Dictionary:
	var frame = Pose.IDLE
	var offset = Vector2.ZERO
	var strike = false
	var action_end = 0.0
	if actor.motion == MatchGame.MOTION_WALK:
		action_end = WALK_MOTION_SECONDS
	elif actor.motion == MatchGame.MOTION_ATTACK:
		action_end = PLAYER_ATTACK_SECONDS

	if elapsed < action_end:
		var progress = clamp(elapsed / action_end, 0.0, 1.0)
		if actor.motion == MatchGame.MOTION_WALK:
			var step = int(progress * 4)
			if step % 2 == 0:
				frame = Pose.STEP_A if (turn + step / 2) % 2 == 0 else Pose.STEP_B
			offset = (actor.facing * (progress - 1.0) * cell).round()
		else:
			var reach = 0.0
			if progress < 0.25:
				frame = Pose.WINDUP
				reach = -8.0 * progress
			elif progress < 0.65:
				frame = Pose.STRIKE
				reach = lerp(-2.0, 5.0, min(1.0, (progress - 0.25) / 0.2))
			else:
				frame = Pose.FOLLOW_THROUGH
				reach = 5.0 * (1.0 - progress) / 0.35
			strike = progress >= 0.35 and progress < 0.8
			offset = (actor.facing * reach * scale).round()
	elif actor.hurt > 0 and elapsed < action_end + FLASH_SECONDS:
		frame = Pose.HIT
		offset.x = scale if elapsed < action_end + FLASH_SECONDS * 0.5 else -scale
	else:
		# Keep breathing between turns, with a different phase for each player.
		var ticks = now + actor.id * 227
		if actor.hp * 3 <= actor.get("max_hp", MatchGame.MAX_HP):
			frame = Pose.TIRED if ticks % 800 < 350 else Pose.PANT
		elif ticks % 2200 < 650:
			frame = Pose.BREATHE
	return {"offset": offset, "frame": frame, "strike": strike}


static func enemy_pose(actor: Dictionary, elapsed: float, visible: Dictionary, cell: int) -> Dictionary:
	var offset = Vector2.ZERO
	var frame = 0
	var attacking = actor.motion == MatchGame.MOTION_ATTACK and elapsed < ATTACK_MOTION_SECONDS
	if actor.pos != actor.from and visible.has(actor.from) and elapsed < WALK_MOTION_SECONDS:
		offset = ((actor.from - actor.pos) * cell * (1.0 - elapsed / WALK_MOTION_SECONDS)).round()
	elif attacking and not actor.ranged:
		offset = (actor.facing * sin(elapsed / ATTACK_MOTION_SECONDS * PI) * 8).round()
	if attacking:
		frame = 1
	if actor.hurt > 0 and elapsed < FLASH_SECONDS:
		frame = 2
	return {"frame": frame, "offset": offset, "attacking": attacking}
