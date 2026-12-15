class_name SnapshotInterpolator
extends RefCounted
## Smooth movement for things another machine simulates (other players,
## enemies).
##
## Snapshots arrive stamped with the server's physics tick, at an uneven pace.
## We show them a little in the past (`delay_ticks`), always between two
## snapshots we already have, so movement stays smooth even when packets are
## late. The playback clock speeds up or slows down slightly to keep that
## delay as the network rate changes.

## How far in the past to show, in server ticks (6 ticks = 100 ms at 60 Hz).
var delay_ticks: float = 6.0

## Result of the last sample().
var position := Vector3.ZERO
var yaw := 0.0
## Whether the player was dashing at the shown time (not blended: it switches
## at the snapshot where it changed, in step with the position).
var dashing := false
## Same for attacking, and which attack (clip index, attack number).
var attacking := false
var attack_index := 0
var attack_count := 0
var special_attacking := false
var charging := false
## Anything else the owner sends with each snapshot (not blended: it
## switches at its snapshot, in step with the position, like `dashing`).
var extra: Variant = null

var _snapshots: Array[Dictionary] = []  # {tick, position, yaw, dashing, attacking, attack_index, attack_count, special_attacking, charging, extra}, oldest first
var _render_tick := -1.0

const MAX_SNAPSHOTS := 60
## Farther than this from the target time (in ticks): jump instead of catching up.
const RESYNC_TICKS := 30.0
## How strongly the playback clock catches up (fraction of the drift per tick).
const CATCH_UP_RATE := 0.02
const MAX_CATCH_UP := 0.2


func push(tick: int, snapshot_position: Vector3, snapshot_yaw: float, snapshot_dashing: bool = false, snapshot_attacking: bool = false, snapshot_attack_index: int = 0, snapshot_attack_count: int = 0, snapshot_special_attacking: bool = false, snapshot_charging: bool = false, snapshot_extra: Variant = null) -> void:
	if not _snapshots.is_empty() and tick <= _snapshots.back().tick:
		return  # Old or duplicate.
	_snapshots.append({"tick": tick, "position": snapshot_position, "yaw": snapshot_yaw, "dashing": snapshot_dashing, "attacking": snapshot_attacking, "attack_index": snapshot_attack_index, "attack_count": snapshot_attack_count, "special_attacking": snapshot_special_attacking, "charging": snapshot_charging, "extra": snapshot_extra})
	if _snapshots.size() > MAX_SNAPSHOTS:
		_snapshots.pop_front()


func has_data() -> bool:
	return not _snapshots.is_empty()


## Moves the playback clock forward by `delta` seconds and updates
## `position` / `yaw`. Returns false while there is nothing to show yet.
func sample(delta: float) -> bool:
	if _snapshots.is_empty():
		return false

	var tick_rate := float(Engine.physics_ticks_per_second)
	var target_tick: float = _snapshots.back().tick - delay_ticks
	var drift := target_tick - _render_tick
	if _render_tick < 0.0 or absf(drift) > RESYNC_TICKS:
		_render_tick = target_tick
	else:
		var speed := 1.0 + clampf(drift * CATCH_UP_RATE, -MAX_CATCH_UP, MAX_CATCH_UP)
		_render_tick += delta * tick_rate * speed

	# Keep only the newest snapshot at or before the playback time, and later ones.
	while _snapshots.size() >= 2 and _snapshots[1].tick <= _render_tick:
		_snapshots.pop_front()

	var from: Dictionary = _snapshots[0]
	dashing = from.dashing
	attacking = from.attacking
	attack_index = from.attack_index
	attack_count = from.attack_count
	special_attacking = from.special_attacking
	charging = from.charging
	extra = from.extra
	if _snapshots.size() == 1 or _render_tick <= from.tick:
		# Nothing newer to move towards: hold the latest known state.
		position = from.position
		yaw = from.yaw
		return true

	var to: Dictionary = _snapshots[1]
	var t := clampf((_render_tick - from.tick) / float(to.tick - from.tick), 0.0, 1.0)
	position = from.position.lerp(to.position, t)
	yaw = lerp_angle(from.yaw, to.yaw, t)
	return true
