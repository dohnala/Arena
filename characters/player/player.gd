class_name Player
extends CharacterBody3D
## A player: movement and dash rules. Its look and animation live in
## Pivot/PlayerModel, which only follows how the player moves.
## Server rolls and local tooltips share the same per-attack damage ranges.
## Confirmed hits also deal fixed poise damage independent of the health roll.
## The enemy uses the attack kind to decide whether it can break poise.
## Charge scales each target's roll by forward travel at first contact.
## A straight sweep stops Charge at the first blocker without sliding along it.
## Roll keeps the clip's movement curve, scaled to the configured clear distance.
## The server checks the roll clock before damage or contact feedback.
## Roll remembers a combo step, never a request to attack. A completed
## strike earns the next step, while an interrupted strike repeats its own.
## Only the attacker receives the full roll for each confirmed hit, including kills.
## Confirmed hits carry pain severity. The replicated death pose owns the last cry.
## Movement takes over primary attack travel until the next swing. Spins
## keep their authored turn without rotating the movement or roll direction.
## A ready roll wins simultaneous presses. Ground Slam cancels a swing,
## commits through landing and lets the next action cut the recovery short.
## One short-lived request can cross a committed action or cooldown. The
## primary combo keeps its own timing. Both survive prediction corrections.
##
## Held primary uses live aim at each transition, after explicit requests.
## Slashes chain sooner than spins without speeding up the clips or solo recovery.
## An unchained swing restores steering speed from its chain point using the
## existing attack clock so prediction needs no separate recovery timer.
## The node is named after the owner's peer id. It doesn't decide by itself
## when to move: its Networking child (PlayerNetworking) calls simulate() once
## per physics tick with the input to use. That way the server, the owner's
## prediction and replays after a server correction all run the same code.
## Teammates pass through each other so delayed remote poses cannot block prediction.
## Offline, this game is the server and owns player "1".
## Enemies with directional wounds receive the sword arc for slashes and Ground Slam.
## The server locks the death position, facing and clip once. Dead players stay
## connected and visible but stop simulating and cannot be targeted.
## Each enemy hit sends its own world-space spray direction to current viewers,
## plus the attack's hit sound path (protocol 36), played at this Warrior's chest.
## Enemy hits pass the Impact that landed to take_damage (slash, finisher, Slam
## or charge), which the Husk sends with its wound (protocol 37).

## Confirm contact once per swing or charge. Only the owner receives feedback.
enum Impact { SLASH, FINISHER, CHARGE, DAMAGE, SLAM }
enum Pain { NONE, SMALL, HEAVY }
signal impact_confirmed(kind: Impact, direction: Vector3)
signal damage_dealt(amount: int, anchor: Vector3, kind: Impact, drift: Vector3)

## Every Player is in this group.
const GROUP := &"players"
## Grounded blocking enemies also use the player layer. Keep it in the mask
## and exempt only player pairs on every peer, including late joins.
const PLAYER_LAYER := 1 << 1
const WORLD_LAYER := 1 << 0

enum Action { NONE, PRIMARY, SLAM, CHARGE, ROLL }

## A tiny ground offset (m) distinguishes jumping in place from a full leap.
const MIN_LEAP := 0.01

## How early (s) to accept a press before control or a cooldown returns.
## Zero disables buffering without changing the primary combo window.
@export_range(0.0, 0.3, 0.01, "suffix:s") var input_buffer_duration := 0.15

@export var speed = 10
## Fraction of running speed available while steering slashes and spin finishers.
@export_range(0.1, 1.0, 0.05) var slash_speed_ratio := 0.6
## Time from the chain point to full running speed on the last swing.
@export_range(0.01, 1.0, 0.01, "suffix:s") var attack_movement_recovery_duration := 0.15
## How fast the player speeds up towards `speed`, in m/s². 70 reaches full
## speed in about 0.15 s: still snappy, but the legs have time to get going.
@export var acceleration: float = 70.0
## How fast the player slows down when there is no input, in m/s².
@export var deceleration: float = 80.0

## Index into PlayerColors.PALETTE, chosen by the server and sent once when the
## player spawns.
@export var color_index: int = -1:
	set(value):
		color_index = value
		if is_node_ready():
			_apply_color()

## Health went up or down (on every machine: the server's value is synced).
signal health_changed(health: float, max_health: float)

@export_group("Health")
## Health the player spawns with. Lowering it below the current health lowers
## the health too.
@export_range(1.0, 1000.0, 1.0, "or_greater") var max_health := 50.0:
	set(value):
		max_health = maxf(value, 1.0)
		health = health  # Re-clamp.
## Visual drops per enemy hit. Zero disables the spray locally.
@export_range(0, 40) var blood_drop_count := 20
## Gain for the attacking enemy's hit sound on this Warrior (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var enemy_hit_volume_db := 0.0
## Enemy hit sounds play at a random pitch between 1/x and x. 1 = off (raw).
@export_range(1.0, 1.2, 0.005) var enemy_hit_pitch_variation := 1.025
@export_group("")

## Current health, 0..max_health. The server sets it to max_health when the
## player spawns and owns it; ServerSync copies it to the clients.
var health := 50.0:
	set(value):
		var previous := health
		health = clampf(value, 0.0, max_health)
		if health != previous:
			if is_node_ready() and health < previous and not is_dead:
				if health == 0.0:
					if multiplayer.is_server():
						death_pose = [position, get_yaw(), randi_range(1, 2)]
				else:
					$Pivot/PlayerModel.react_to_hit()
			health_changed.emit(health, max_health)

var is_dead := false
## Reliable spawn and on-change data, separate from movement prediction.
var death_pose: Array = []:
	set(value):
		death_pose = value
		if is_node_ready() and not value.is_empty() and not is_dead:
			_die(false)

@export_group("Dash")
## Playback and commitment duration of the entire roll.
@export_range(0.1, 1.5, 0.01, "suffix:s") var dash_duration := 0.42
## Unobstructed travel from the start to the end of the roll.
@export_range(0.5, 20.0, 0.1, "suffix:m") var dash_distance := 6.5
## Protection from Roll start, including when blocked. Zero disables it.
@export_range(0.0, 1.0, 0.01, "suffix:s") var dash_invulnerability := 0.15
## Time after the roll ends to resume the primary combo. Zero resets it.
@export_range(0.0, 1.5, 0.01, "suffix:s") var roll_combo_window := 0.5
## Time after a dash starts before you can dash again, in seconds.
@export var dash_cooldown: float = 2.0

@export_group("Attack")
## How long (s) every sword attack lasts: each animation is sped up or slowed
## down to fit, whatever its own length. Roll, charge and slam can cancel it.
##
## Combo: the first attack is attack_slash_1. Pressing again late in an
## attack (from combo_input_window before its hit is done to its end) queues
## the next one: attack_slash_2, then a finisher (see FINISHERS), then the
## combo starts over. Earlier presses are ignored. Only chaining cuts recovery.
@export_range(0.2, 3.0, 0.05, "or_greater", "suffix:s") var attack_duration: float = 1.0
## During an attack, a press only queues the next attack this close (s) to the
## moment the current hit is done; earlier presses are ignored, so clicks made
## while an attack is still swinging don't carry over.
@export var combo_input_window: float = 0.2
## Base chain rate for taps and holds. Spins use the full interval (1 / attack_speed).
@export_range(0.1, 10.0, 0.1, "or_greater", "suffix:/s") var attack_speed: float = 1.5
## Fraction of the base interval after either slash (34 of 40 ticks at 60 Hz).
@export_range(0.1, 1.0, 0.01, "suffix:×") var slash_chain_ratio: float = 0.85
## Attacks stop moving the player forward this far (m) from the enemy in their
## way (between the two bodies), close enough for the sword to land.
@export var attack_stop_gap: float = 0.3
## An enemy is in an attack's way when it is no further to the side of the
## attack's line than its radius plus this (m).
@export var attack_path_margin: float = 0.3
## Playback speed of the leap and its interruptible landing recovery.
@export var special_attack_speed: float = 1.5
## Seconds between Ground Slam starts, including flight and recovery.
@export_range(0.0, 60.0, 0.1, "or_greater", "suffix:s") var special_cooldown := 5.0

@export_group("Charge")
## How far the charge carries the player (m) when nothing is in the way. The
## player can't steer, attack or dash meanwhile; walls and enemies that block
## movement stop it early.
@export_range(1.0, 50.0, 0.5, "or_greater", "suffix:m") var charge_distance: float = 8.0
## How fast the player charges (m/s): the charge lasts charge_distance / this.
@export_range(1.0, 100.0, 0.5, "or_greater", "suffix:m/s") var charge_speed: float = 24.0
## Time after a charge starts before you can charge again (s).
@export_range(0.0, 60.0, 0.1, "or_greater", "suffix:s") var charge_cooldown: float = 5.0
## The charge damages every enemy it passes within this distance (m) of the
## player's body (once each per charge).
@export_range(0.0, 3.0, 0.05, "or_greater", "suffix:m") var charge_hit_margin: float = 0.4

@export_group("Damage")
## Each hit deals a whole number of damage from base_damage_min to
## base_damage_max (both included), before modifiers.
@export_range(0, 1000, 1, "or_greater") var base_damage_min: int = 2
@export_range(0, 1000, 1, "or_greater") var base_damage_max: int = 3
## Base damage per hit for both opening slashes.
@export_range(1, 1000, 1, "suffix:%") var slash_damage_percent := 100
## Base damage per enemy hit by either spinning finisher.
@export_range(1, 1000, 1, "suffix:%") var finisher_damage_percent := 160
## Base damage at the start of a charge.
@export_range(1, 1000, 1, "suffix:%") var charge_min_damage_percent := 120
## Maximum base damage in the final distance tier.
@export_range(1, 1000, 1, "suffix:%") var charge_damage_percent := 200
## Equal portions of charge_distance, including the first and last tiers.
@export_range(2, 20, 1) var charge_damage_tiers := 5
## Base damage per enemy inside the landing area.
@export_range(1, 1000, 1, "suffix:%") var slam_damage_percent := 300
## How far primary attacks reach (m), from the player's centre to the edge of
## an enemy's body. Which way each attack sweeps comes from AttackHits.
@export_range(0.5, 10.0, 0.05, "or_greater", "suffix:m") var primary_attack_distance: float = 2.3
## Radius (m) of the special attack's landing hit, from its centre to the
## edge of an enemy's body.
@export_range(0.5, 10.0, 0.05, "or_greater", "suffix:m") var special_attack_distance: float = 3.0
## How far (m) ahead of the player, the way it leapt, the landing hit is
## centred (where the sword comes down).
@export_range(0.0, 5.0, 0.05, "or_greater", "suffix:m") var special_attack_offset: float = 1.0

@export_group("Poise damage")
## Pressure from each of the two regular slashes.
@export_range(0, 1000, 1) var slash_poise := 10
## Pressure from either spin.
@export_range(0, 1000, 1) var finisher_poise := 30
## Charge applies full pressure at every distance.
@export_range(0, 1000, 1) var charge_poise := 40
## Pressure per enemy caught in the landing circle.
@export_range(0, 1000, 1) var slam_poise := 50

@export_group("Knockback")
## How hard each kind of hit is (an impulse, kg·m/s), passed to the enemy
## with the hit's direction: away from the player for sword hits, from the
## landing for the special attack, mostly along the charge for the charge.
## Enemies react harder to heavy hits (see TempleHusk.heavy_impulse: 300, so
## by default the finisher, the special and the charge).
@export_range(0.0, 2000.0, 5.0, "or_greater", "suffix:kg·m/s") var knockback_slash: float = 150.0
@export_range(0.0, 2000.0, 5.0, "or_greater", "suffix:kg·m/s") var knockback_finisher: float = 300.0
@export_range(0.0, 2000.0, 5.0, "or_greater", "suffix:kg·m/s") var knockback_special: float = 350.0
@export_range(0.0, 2000.0, 5.0, "or_greater", "suffix:kg·m/s") var knockback_charge: float = 500.0

## Turns towards the movement direction; holds the model. A getter rather than
## @onready because PlayerNetworking (a child) uses it before our _ready.
var pivot: Node3D:
	get:
		return $Pivot

# Direction the player last moved (or attacked) in; dashes go this way when
# standing still.
var facing_direction: Vector3 = Vector3.FORWARD

var _pending_action := Action.NONE
var _pending_left := 0.0
var _pending_direction := Vector3.ZERO
## Aimed slams remember a ground point. Zero aim still means a full leap.
var _pending_landing := Vector3.ZERO

## Also passed on to the model, which plays the roll while it is true (set
## by the simulation, by server corrections, and for other players by
## PlayerNetworking from the interpolated snapshots).
var is_dashing: bool = false:
	set(value):
		is_dashing = value
		if is_node_ready():
			$Pivot/PlayerModel.dashing = value
var dash_direction: Vector3 = Vector3.ZERO
var dash_elapsed: float = 0.0
var dash_cooldown_left: float = 0.0

## Attack state, also passed on to the model (see _show_attack()), which plays
## attack clip `attack_index` while attacking. `attack_count` counts started
## attacks (also seeds which clip comes next, so every machine picks the
## same one).
var is_attacking: bool = false:
	set(value):
		is_attacking = value
		if not value:
			steering_slash = false
		_show_attack()
var attack_index: int = 0:
	set(value):
		attack_index = value
		_show_attack()
var attack_count: int = 0:
	set(value):
		attack_count = value
		_show_attack()
## Direction the attack started in (its root motion and turn are relative to
## it).
var attack_direction: Vector3 = Vector3.ZERO
## How far (m) the current attack (or special attack) may carry the player
## forward: for primary attacks up to striking distance of the first enemy in
## their way, so they stick to an enemy instead of running through it; for
## the special attack as far as it was aimed (see start_special()); -1 = no
## limit.
var attack_reach: float = -1.0
## Latched even after braking so a partial lunge never resumes mid-swing.
var steering_slash := false:
	set(value):
		steering_slash = value
		if is_node_ready():
			($Pivot/PlayerModel as PlayerModel).steering_slash = value
var attack_elapsed: float = 0.0
## Which step of the combo the current attack is (see COMBO_*).
var combo_step: int = 0
var _roll_combo_step := COMBO_OPENER
var _roll_combo_left := 0.0
## Attack pressed during an attack: chain another one (aimed at `queued_aim`).
var attack_queued: bool = false
var queued_aim: Vector3 = Vector3.ZERO

## Per attack clip (in the model's selector order), from the model: name,
## length (s, at speed 1), when its last hit is done (s of clip time), the path
## it moves the player along and how it turns the player (root motion and
## root rotation, see PlayerModel.get_root_motion() / get_root_yaw()).
var _attack_clips := PackedStringArray()
var _attack_lengths := PackedFloat32Array([1.0])
var _attack_strike_ends := PackedFloat32Array([1.0])
var _attack_paths: Array[PackedVector2Array] = []
var _attack_yaws: Array[PackedFloat32Array] = []

## Special (jump) attack in progress; passed on to the model.
var is_special_attacking: bool = false:
	set(value):
		is_special_attacking = value
		if is_node_ready():
			$Pivot/PlayerModel.special_direction = attack_direction
			$Pivot/PlayerModel.special_attacking = value
var special_elapsed: float = 0.0
var special_cooldown_left := 0.0
## The roll's path (root motion) and length (s, at speed 1), from the model.
var _dash_path := PackedVector2Array()
var _dash_clip_length := 1.0
## Length (s, at speed 1) of the special attack clip, its leap's path and
## turn.
var _special_length := 1.0
var _special_path := PackedVector2Array()
var _special_yaw := PackedFloat32Array()
var _special_strike_end := 1.0

## Charge (see start_charge()) in progress; passed on to the model, which
## holds the charge pose meanwhile.
var is_charging: bool = false:
	set(value):
		is_charging = value
		if is_node_ready():
			$Pivot/PlayerModel.charging = value
var charge_direction: Vector3 = Vector3.ZERO
## How far (m) the current charge has carried the player so far.
var charge_travelled: float = 0.0
var charge_cooldown_left: float = 0.0
## Server: enemies the current charge has already damaged (enemy → true).
var _charge_hits: Dictionary = {}

## Server: enemies each hit of the current attack has already damaged, one
## Dictionary (enemy → true) per hit (see AttackHits). Damage is dealt only
## by the server, so this isn't part of the simulation state.
var _hit_enemies: Array[Dictionary] = []

## Combo steps (combo_step) and the clips they play.
const COMBO_OPENER := 1
const COMBO_SECOND := 2
const COMBO_FINISHER := 3
const OPENER_CLIP := &"attack_slash_1"
const SECOND_CLIP := &"attack_slash_2"
## Finisher clips and how likely each is (relative weights).
const FINISHERS := {
	&"attack_spin_low": 3,
	&"attack_spin_high": 3,
}


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = PLAYER_LAYER
	collision_mask = WORLD_LAYER | PLAYER_LAYER
	for teammate: Player in get_tree().get_nodes_in_group(GROUP):
		if teammate != self:
			add_collision_exception_with(teammate)
			teammate.add_collision_exception_with(self)
	if multiplayer.is_server():
		health = max_health
	_apply_color()
	_refresh_rings(get_tree())
	var model: PlayerModel = $Pivot/PlayerModel
	model.run_speed = speed
	model.slash_speed = speed * slash_speed_ratio
	model.configure_dash(dash_duration)
	_dash_path = model.get_dash_root_motion().duplicate()
	_dash_clip_length = model.get_dash_length()
	# Root motion trails the animation switch by one tick. Scale to the
	# last sampled pose, not the unused tail of the animation.
	var end_time := _root_clip_time(dash_duration, _dash_clip_length / dash_duration)
	var travel := _path_offset(_dash_path, end_time).length()
	if travel > 0.0:
		for i in _dash_path.size():
			_dash_path[i] *= dash_distance / travel
	_attack_clips = model.get_attack_clips()
	_attack_lengths = model.get_attack_lengths()
	_attack_strike_ends = model.get_attack_strike_ends()
	_attack_paths = model.get_attack_root_motions()
	_attack_yaws = model.get_attack_root_yaws()
	model.configure_attack(attack_duration)
	_special_length = model.get_special_length()
	_special_path = model.get_special_root_motion()
	_special_yaw = model.get_special_root_yaw()
	_special_strike_end = model.get_special_strike_end()
	model.configure_special(special_attack_speed, special_attack_distance, special_attack_offset)
	if not death_pose.is_empty():
		_die(true)


func _die(already_dead: bool) -> void:
	is_dead = true
	$Networking.set_physics_process(false)
	$Networking.set_process(false)
	position = death_pose[0]
	pivot.position = Vector3.ZERO
	set_yaw(death_pose[1])
	velocity = Vector3.ZERO
	is_attacking = false
	is_special_attacking = false
	is_dashing = false
	is_charging = false
	attack_queued = false
	_clear_roll_combo()
	_clear_pending()
	$CollisionShape3D.set_deferred(&"disabled", true)
	$Pivot/PlayerModel.die(death_pose[2], already_dead)


## Movement advances before enemy strikes. Include the step ending at the
## boundary so the first nine physics ticks at 60 Hz are protected.
func is_roll_invulnerable() -> bool:
	return is_dashing and dash_invulnerability > 0.0 and (
			dash_elapsed <= dash_invulnerability or is_equal_approx(dash_elapsed, dash_invulnerability))


## Server: the reaction is visual only, with no knockback or input lock.
## `hit_sound`: the attack's own contact sound (EnemyAttack.hit_sound), sent
## by path with the blood so every viewer hears it at this Warrior.
func take_damage(amount: float, blow := Vector3.ZERO, hit_sound: AudioStream = null,
		heavy_reaction := false) -> void:
	if is_dead or amount <= 0.0 or not multiplayer.is_server() or is_roll_invulnerable():
		return
	if not blow.is_zero_approx():
		var sound_path := hit_sound.resource_path if hit_sound else ""
		var pain := Pain.HEAVY if heavy_reaction else Pain.SMALL
		if amount >= health:
			pain = Pain.NONE
		_rpc_blood(blow, sound_path, pain)
		if Network.is_online():
			for viewer: Player in get_tree().get_nodes_in_group(GROUP):
				if not viewer.is_local():
					_rpc_blood.rpc_id(viewer.get_peer_id(), blow, sound_path, pain)
	_confirm_impact(Impact.DAMAGE, blow)
	health -= amount


## Server only. Cosmetic cues can be lost without delaying later gameplay events.
func _confirm_impact(kind: Impact, direction: Vector3) -> void:
	if is_local():
		_rpc_impact(kind, direction)
	elif Network.is_online():
		_rpc_impact.rpc_id(get_peer_id(), kind, direction)


@rpc("authority", "call_remote", "unreliable")
func _rpc_impact(kind: Impact, direction: Vector3) -> void:
	if is_local():
		impact_confirmed.emit(kind, direction)


## Anchor to the rendered chest, including prediction smoothing. Separate
## one-shots keep simultaneous hits from overwriting one another.
@rpc("authority", "call_remote", "reliable")
func _rpc_blood(blow: Vector3, sound_path: String, pain: Pain) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if sound_path.begins_with("res://assets/audio/") and ResourceLoader.exists(sound_path):
		_play_enemy_hit(load(sound_path))
	if pain != Pain.NONE:
		$Pivot/PlayerModel.queue_pain(pain)
	if blood_drop_count == 0:
		return
	IchorSpray.burst_blood(self, pivot.global_position + Vector3.UP * 0.65, blow, blood_drop_count)


## One voice per hit at the chest, so simultaneous hits don't cut each other off.
## Clients show enemies SYNC_DELAY_TICKS in the past but get this event at
## once, so wait that long: the contact then lands on the swing they see.
func _play_enemy_hit(sound: AudioStream) -> void:
	var voice := AudioStreamPlayer3D.new()
	voice.stream = sound
	voice.unit_size = 32.0  # Match the other combat sounds at the camera distance.
	voice.max_db = 0.0
	voice.volume_db = enemy_hit_volume_db
	# Each viewer varies the single take slightly so repeated hits differ.
	voice.pitch_scale = randf_range(1.0 / enemy_hit_pitch_variation, enemy_hit_pitch_variation)
	voice.finished.connect(voice.queue_free)
	pivot.add_child(voice)
	voice.position.y = 0.65
	if multiplayer.is_server():
		voice.play()
	else:
		get_tree().create_timer(EnemyBody.SYNC_DELAY_TICKS / Engine.physics_ticks_per_second).timeout.connect(voice.play)


func _exit_tree() -> void:
	# This player is still in the group here, so count after it has left.
	_refresh_rings.call_deferred(get_tree())


## The colour rings only tell players apart, so a player alone in the arena has
## none. Each machine counts its own Player nodes: purely visual, no sync.
static func _refresh_rings(tree: SceneTree) -> void:
	if not is_instance_valid(tree):
		return
	var players := tree.get_nodes_in_group(GROUP).filter(
			func(node: Node) -> bool: return node.is_inside_tree() and not node.is_queued_for_deletion())
	for player: Player in players:
		(player.get_node(^"Pivot/PlayerModel") as PlayerModel).set_ring_visible(players.size() > 1)


## The peer that controls this player (its node name).
func get_peer_id() -> int:
	return name.to_int()


## True on the machine of the person playing this capsule.
func is_local() -> bool:
	return get_peer_id() == multiplayer.get_unique_id()


func _apply_color() -> void:
	$Pivot/PlayerModel.set_color(PlayerColors.get_color(color_index))


#region Simulation

## Advances the player by one physics tick.
## `direction`: ground direction from the input (cleaned up here, because on
## the server it comes from the network). `dash_pressed` / `attack_pressed` /
## `special_pressed` / `charge_pressed`: the button was pressed this tick.
## `aim`: ground direction to attack (or charge) in (towards the mouse
## cursor), or zero to attack the way the player faces.
func simulate(direction: Vector3, dash_pressed: bool, attack_pressed: bool, special_pressed: bool, charge_pressed: bool, aim: Vector3, delta: float, attack_held: bool = false) -> void:
	if is_dead:
		return
	direction = _clean_direction(direction)
	dash_cooldown_left = _remaining(dash_cooldown_left, delta)
	charge_cooldown_left = _remaining(charge_cooldown_left, delta)
	special_cooldown_left = _remaining(special_cooldown_left, delta)

	if direction != Vector3.ZERO:
		facing_direction = direction

	if _pending_action != Action.NONE:
		_pending_left -= delta
		if _pending_left < 0.0 and not is_zero_approx(_pending_left):
			_clear_pending()
	var request := requested_action(dash_pressed, attack_pressed, special_pressed, charge_pressed)
	_resolve_action(request, direction, aim, attack_held)
	# Consume time after input so all 30 ticks at 60 Hz accept a follow-up.
	if not is_dashing and _roll_combo_left > 0.0:
		_roll_combo_left = _remaining(_roll_combo_left, delta)
		if _roll_combo_left == 0.0:
			_clear_roll_combo()

	if is_charging:
		process_charge(delta)
		return

	if is_special_attacking:
		process_special(delta)
		return

	if is_attacking:
		process_attack(direction, delta, attack_held, aim)
		return

	if is_dashing:
		process_dash(delta)
		return

	if direction != Vector3.ZERO:
		# Setting the basis property will affect the rotation of the node.
		pivot.basis = Basis.looking_at(direction)

	_move_ground(direction, speed, delta)


## Avoid losing a tick to a small positive remainder at the cooldown boundary.
static func _remaining(seconds: float, delta: float) -> float:
	var left := seconds - delta
	return 0.0 if left <= 0.0 or is_zero_approx(left) else left


## The input reader needs the same winner to choose the one aim vector sent
## with the buttons. It samples before this tick's cooldown decrement.
func requested_action(roll: bool, primary: bool, slam: bool, charge: bool, advance := 0.0) -> Action:
	if not (roll or primary or slam or charge):
		return Action.NONE
	# Prefer a ready action. Only consider an early press if none is ready.
	for window: float in [advance, advance + input_buffer_duration]:
		if roll and _remaining(dash_cooldown_left, window) == 0.0:
			return Action.ROLL
		if charge and _remaining(charge_cooldown_left, window) == 0.0:
			return Action.CHARGE
		if slam and _remaining(special_cooldown_left, window) == 0.0:
			return Action.SLAM
		if primary:
			return Action.PRIMARY
	return Action.NONE


func _clear_pending() -> void:
	_pending_action = Action.NONE
	_pending_left = 0.0
	_pending_direction = Vector3.ZERO
	_pending_landing = Vector3.ZERO


func _resolve_action(request: Action, direction: Vector3, aim: Vector3, attack_held: bool) -> void:
	# Repeated sword presses must not displace a requested dodge.
	if request == Action.PRIMARY and _pending_action == Action.ROLL:
		request = Action.NONE
	if request == Action.PRIMARY and is_attacking:
		if attack_elapsed >= _chain_time() - combo_input_window:
			_clear_pending()
			attack_queued = true
			queued_aim = _clean_direction(aim)
		request = Action.NONE

	if request != Action.NONE:
		_pending_action = request
		_pending_left = input_buffer_duration
		_pending_direction = facing_direction
		_pending_landing = Vector3.ZERO
		if request == Action.SLAM:
			var offset := _clean_leap(aim)
			if offset != Vector3.ZERO:
				_pending_landing = position + offset
				_pending_direction = Vector3.ZERO
		elif request != Action.ROLL:
			var heading := _clean_direction(aim)
			if heading != Vector3.ZERO:
				_pending_direction = heading

	if is_charging or is_dashing:
		return
	if is_special_attacking:
		if special_elapsed < get_special_landed_time():
			return
		if direction != Vector3.ZERO:
			is_special_attacking = false

	match _pending_action:
		Action.ROLL:
			if dash_cooldown_left > 0.0:
				return
			if direction == Vector3.ZERO:
				facing_direction = _pending_direction
			start_dash()
		Action.CHARGE:
			if charge_cooldown_left > 0.0:
				return
			is_special_attacking = false
			start_charge(_pending_direction)
		Action.SLAM:
			if special_cooldown_left > 0.0:
				return
			var offset := Vector3.ZERO
			if _pending_direction == Vector3.ZERO:
				offset = _pending_landing - position
				offset.y = 0.0
				# Reaching the point during a roll means leap in place.
				if offset.length_squared() <= 0.000001:
					offset = facing_direction * MIN_LEAP
			else:
				facing_direction = _pending_direction
			start_special(offset)
		Action.PRIMARY:
			is_special_attacking = false
			start_attack(_pending_direction, _roll_combo_step, direction)
		Action.NONE:
			if attack_held and not is_attacking:
				is_special_attacking = false
				start_attack(_clean_direction(aim), _roll_combo_step, direction)
			return
	_clear_pending()


func _move_ground(direction: Vector3, limit: float, delta: float) -> void:
	var target_velocity := direction * limit
	var rate := acceleration if direction != Vector3.ZERO else deceleration
	var ground_velocity := Vector3(velocity.x, 0, velocity.z).move_toward(target_velocity, rate * delta)
	velocity = Vector3(ground_velocity.x, 0, ground_velocity.z)
	move_and_slide()


## Everything simulate() depends on, so another machine can continue from it.
## New fields go at the end: PlayerNetworking reads position and yaw by index.
## Keep the former queued_special slot (17) reserved to preserve all indices.
func get_sim_state() -> Array:
	return [position, get_yaw(), facing_direction, is_dashing, dash_direction, dash_elapsed, dash_cooldown_left, velocity,
		is_attacking, attack_elapsed, attack_direction, attack_index, attack_count, attack_queued, queued_aim,
		is_special_attacking, special_elapsed, false, combo_step, attack_reach,
		is_charging, charge_direction, charge_travelled, charge_cooldown_left, is_dead, steering_slash,
		special_cooldown_left, _pending_action, _pending_left, _pending_direction, _pending_landing,
		_roll_combo_step, _roll_combo_left]


func set_sim_state(state: Array) -> void:
	position = state[0]
	set_yaw(state[1])
	facing_direction = state[2]
	is_dashing = state[3]
	dash_direction = state[4]
	dash_elapsed = state[5]
	dash_cooldown_left = state[6]
	velocity = state[7]
	is_attacking = state[8]
	attack_elapsed = state[9]
	attack_direction = state[10]
	attack_index = state[11]
	attack_count = state[12]
	attack_queued = state[13]
	queued_aim = state[14]
	is_special_attacking = state[15]
	special_elapsed = state[16]
	combo_step = state[18]
	attack_reach = state[19]
	is_charging = state[20]
	charge_direction = state[21]
	charge_travelled = state[22]
	charge_cooldown_left = state[23]
	is_dead = state[24]
	steering_slash = state[25]
	special_cooldown_left = state[26]
	_pending_action = state[27]
	_pending_left = state[28]
	_pending_direction = state[29]
	_pending_landing = state[30]
	_roll_combo_step = state[31]
	_roll_combo_left = state[32]


## Which way the capsule faces, as a rotation around the vertical axis.
func get_yaw() -> float:
	return pivot.rotation.y


func set_yaw(yaw: float) -> void:
	pivot.rotation = Vector3(0, yaw, 0)


## A leap aim (see start_special()) flattened to the ground. Its length only
## ever shortens the leap, so it needs no cap.
func _clean_leap(aim: Vector3) -> Vector3:
	aim.y = 0
	return aim if aim.length_squared() > 0.000001 else Vector3.ZERO


## Flattened to the ground and kept to length 0 or 1 (no speed hacks).
func _clean_direction(direction: Vector3) -> Vector3:
	direction.y = 0
	if direction.length_squared() < 0.0001:
		return Vector3.ZERO
	return direction.normalized()

#endregion


func _clear_roll_combo() -> void:
	_roll_combo_step = COMBO_OPENER
	_roll_combo_left = 0.0


## Judge progress at cancellation using the same clip clock as damage.
func start_dash() -> void:
	_clear_roll_combo()
	if is_attacking and roll_combo_window > 0.0:
		var clip_time := _root_clip_time(attack_elapsed, _attack_rate())
		var windows := AttackHits.hits_for(_attack_clips[attack_index])
		var completed: bool = not windows.is_empty() and clip_time >= windows.back()[1]
		_roll_combo_step = _next_combo_step() if completed else combo_step
	is_special_attacking = false
	is_attacking = false
	attack_queued = false
	combo_step = 0
	is_dashing = true
	dash_elapsed = 0.0
	dash_direction = facing_direction
	dash_cooldown_left = dash_cooldown
	pivot.basis = Basis.looking_at(dash_direction)


func process_dash(delta: float) -> void:
	# The player follows the roll's own path (root motion), the whole clip
	# stretched over dash_duration, so the roll ends standing as the dash ends.
	var rate := _dash_clip_length / dash_duration
	var before := dash_elapsed
	dash_elapsed = min(dash_elapsed + delta, dash_duration)
	_follow_root_motion(_dash_path, _root_clip_time(before, rate), _root_clip_time(dash_elapsed, rate), dash_direction, delta)

	if dash_elapsed >= dash_duration:
		is_dashing = false
		if _roll_combo_step != COMBO_OPENER:
			_roll_combo_left = roll_combo_window
		velocity = Vector3.ZERO


#region Charge

## Charge: the player rushes charge_distance along `aim` (zero = the way it
## faces) at charge_speed, sword thrust ahead, damaging every enemy it passes.
## Walls and blocking enemies stop it early. Ends a primary attack it follows.
func start_charge(aim: Vector3) -> void:
	_clear_roll_combo()
	is_attacking = false
	attack_queued = false
	combo_step = 0
	charge_direction = aim if aim != Vector3.ZERO else facing_direction
	charge_travelled = 0.0
	charge_cooldown_left = charge_cooldown
	_charge_hits.clear()
	facing_direction = charge_direction
	pivot.basis = Basis.looking_at(charge_direction)
	is_charging = true


## Resolve hits along the completed part of the step, including a blocking
## enemy at the endpoint. Discard the remainder instead of sliding.
func process_charge(delta: float) -> void:
	var step := minf(charge_speed * delta, charge_distance - charge_travelled)
	var start := global_position
	var collision := move_and_collide(charge_direction * step, false, safe_margin)
	velocity = Vector3.ZERO
	var moved := (global_position - start).dot(charge_direction)
	charge_travelled += clampf(moved, 0.0, step)
	_apply_charge_hits(start, global_position)
	if collision or charge_travelled >= charge_distance - 0.001:
		is_charging = false


## Server: damages the enemies the charge passed this tick (body to body
## within charge_hit_margin of the path from `from` to `to`), once each.
func _apply_charge_hits(from: Vector3, to: Vector3) -> void:
	if not multiplayer.is_server():
		return
	from.y = 0
	to.y = 0
	for enemy: Node3D in AttackTargeting.enemies(get_tree()):
		if _charge_hits.has(enemy):
			continue
		var at := enemy.global_position
		at.y = 0
		var closest := Geometry3D.get_closest_point_to_segment(at, from, to)
		var radius := AttackTargeting.radius_of(enemy) + _body_radius() + charge_hit_margin
		if closest.distance_to(at) <= radius:
			if _charge_hits.is_empty():
				_confirm_impact(Impact.CHARGE, charge_direction)
			_charge_hits[enemy] = true
			# Along the charge, and partly aside off its path (parting).
			var aside := at - closest
			if aside.length_squared() > 0.0001:
				aside = aside.normalized() * 0.6
			var travel := _charge_contact_distance(from, to, at, radius)
			_deal_hit(enemy, (charge_direction + aside).normalized(), knockback_charge, Impact.CHARGE, travel)


## The sweep already hit. Find where it entered the expanded enemy circle
## so a tick crossing a tier boundary doesn't promote an earlier contact.
func _charge_contact_distance(from: Vector3, to: Vector3, at: Vector3, radius: float) -> float:
	var step := to - from
	var axis := step.normalized()
	var offset := at - from
	var along := offset.dot(axis)
	var lateral_sq := (offset - axis * along).length_squared()
	var entry := clampf(along - sqrt(maxf(0.0, radius * radius - lateral_sq)), 0.0, step.length())
	var remaining := (step.length() - entry) * maxf(0.0, axis.dot(charge_direction))
	return maxf(0.0, charge_travelled - remaining)

#endregion


#region Attack

## How long the current attack lasts (attack_duration, for every clip).
func get_attack_duration() -> float:
	return attack_duration


## Playback rate of the current attack: its clip stretched to attack_duration.
func _attack_rate() -> float:
	return _attack_lengths[attack_index] / attack_duration


## Starts combo step `step` (see COMBO_*). `aim`: direction to strike in;
## zero = the way the player faces.
func start_attack(aim: Vector3, step: int, direction: Vector3) -> void:
	_clear_roll_combo()
	combo_step = step
	attack_index = _attack_clip_for(step)
	attack_count += 1
	attack_elapsed = 0.0
	attack_queued = false
	attack_direction = aim if aim != Vector3.ZERO else facing_direction
	attack_reach = _reach_along(attack_direction)
	_hit_enemies.clear()
	steering_slash = direction != Vector3.ZERO
	if steering_slash:
		velocity = velocity.limit_length(speed * slash_speed_ratio)
	else:
		facing_direction = attack_direction
		velocity = Vector3.ZERO
	pivot.basis = Basis.looking_at(attack_direction)
	is_attacking = true


func process_attack(direction: Vector3, delta: float, attack_held: bool, aim: Vector3) -> void:
	var before := attack_elapsed
	attack_elapsed = min(attack_elapsed + delta, get_attack_duration())
	var rate := _attack_rate()
	if direction != Vector3.ZERO and not steering_slash:
		steering_slash = true
	var from := _root_clip_time(before, rate)
	var to := _root_clip_time(attack_elapsed, rate)
	var chain_time := _combo_time()
	if steering_slash:
		var ratio := slash_speed_ratio
		if not attack_held and not attack_queued and attack_elapsed > chain_time:
			var progress := minf((attack_elapsed - chain_time) / attack_movement_recovery_duration, 1.0)
			ratio = lerpf(slash_speed_ratio, 1.0, progress)
		_move_ground(direction, speed * ratio, delta)
	else:
		_follow_root_motion(_attack_paths[attack_index], from, to, attack_direction, delta, attack_reach)
	_follow_root_rotation(_attack_yaws[attack_index], to, not steering_slash)
	_apply_attack_hits(from, to)
	var auto_chain := attack_held and _pending_action == Action.NONE
	if (attack_queued or auto_chain) and attack_elapsed >= chain_time:
		var next_aim := queued_aim if attack_queued else _clean_direction(aim)
		start_attack(next_aim, _next_combo_step(), direction)
	elif attack_elapsed >= get_attack_duration():
		is_attacking = false
		combo_step = 0


## How far (m) the player can move towards `enemy` before being in striking
## distance of it (attack_stop_gap from its body); 0 when already there.
func get_strike_reach(enemy: Node3D) -> float:
	var to := enemy.global_position - global_position
	to.y = 0
	return maxf(to.length() - AttackTargeting.radius_of(enemy) - _body_radius() - attack_stop_gap, 0.0)


func _body_radius() -> float:
	return ($CollisionShape3D.shape as CapsuleShape3D).radius


## How far an attack along `direction` may carry the player (see
## attack_reach). Enemies are part of the level, so the server and the
## predicting client agree.
func _reach_along(direction: Vector3) -> float:
	return AttackTargeting.reach_along(get_tree(), global_position, direction, _body_radius(), attack_stop_gap, attack_path_margin)


## End of the current strike (s), used to time the primary combo window.
func _chain_time() -> float:
	return _attack_strike_ends[attack_index] / _attack_rate()


## Earliest chain time (s), bounded by the strike end and full clip duration.
func _combo_time() -> float:
	var ratio := 1.0 if combo_step == COMBO_FINISHER else slash_chain_ratio
	return clampf(ratio / attack_speed, _chain_time(), get_attack_duration())


func _next_combo_step() -> int:
	match combo_step:
		COMBO_OPENER:
			return COMBO_SECOND
		COMBO_SECOND:
			return COMBO_FINISHER
		_:
			return COMBO_OPENER  # After a finisher: start over.


## Index (in the model's attack clips) of the clip for combo step `step`.
## The finisher is picked at random by FINISHERS' weights, seeded from the
## player and attack number (not a random generator), so the server, the
## owner's prediction and replays all pick the same one.
func _attack_clip_for(step: int) -> int:
	match step:
		COMBO_SECOND:
			return _clip_index(SECOND_CLIP)
		COMBO_FINISHER:
			var total := 0
			for clip: StringName in FINISHERS:
				total += FINISHERS[clip]
			var roll := posmod(hash([get_peer_id(), attack_count]), total)
			for clip: StringName in FINISHERS:
				roll -= FINISHERS[clip]
				if roll < 0:
					return _clip_index(clip)
			return _clip_index(OPENER_CLIP)
		_:
			return _clip_index(OPENER_CLIP)


func _clip_index(clip: StringName) -> int:
	return maxi(_attack_clips.find(clip), 0)


## How long the special attack lasts: its animation at `special_attack_speed`.
func get_special_duration() -> float:
	return _special_length / special_attack_speed


## When (s after it starts) the special attack has landed and its hit is done;
## from then on movement or a ready action cancels the recovery.
func get_special_landed_time() -> float:
	return _special_strike_end / special_attack_speed


## Jump attack: the player leaps forward along the attack direction with the
## animation (root motion and rotation) and can't steer or act until landing.
## `aim`: where to land, as a ground
## offset from the player: its direction is where to strike, its length how
## far to leap (the leap's full length at most; enemies in the way don't stop
## it, so the player can land in the middle of a pack). Zero = a full leap the
## way the player faces.
## Also ends a primary attack it follows.
func start_special(aim: Vector3) -> void:
	_clear_roll_combo()
	is_attacking = false
	attack_queued = false
	combo_step = 0
	special_cooldown_left = special_cooldown
	special_elapsed = 0.0
	attack_direction = aim.normalized() if aim != Vector3.ZERO else facing_direction
	attack_reach = aim.length() if aim != Vector3.ZERO else -1.0
	_hit_enemies.clear()
	facing_direction = attack_direction
	velocity = Vector3.ZERO
	pivot.basis = Basis.looking_at(attack_direction)
	is_special_attacking = true


func process_special(delta: float) -> void:
	var before := special_elapsed
	special_elapsed = min(special_elapsed + delta, get_special_duration())
	_follow_root_motion(_special_path, _root_clip_time(before, special_attack_speed), _root_clip_time(special_elapsed, special_attack_speed), attack_direction, delta, attack_reach)
	_follow_root_rotation(_special_yaw, _root_clip_time(special_elapsed, special_attack_speed))
	var hit_time := AttackHits.SPECIAL_HIT_TIME
	if _root_clip_time(before, special_attack_speed) < hit_time and _root_clip_time(special_elapsed, special_attack_speed) >= hit_time:
		_apply_special_hit()
	if special_elapsed >= get_special_duration():
		is_special_attacking = false
		velocity = Vector3.ZERO


## Clip time for root motion after `elapsed` seconds of an action played at
## `rate`. The animation starts a physics tick after the action (the
## AnimationTree spends its first update switching to it), so root motion runs
## one tick behind too; otherwise the player would turn and move a tick ahead
## of the pose, and fast spins would sweep the feet around.
static func _root_clip_time(elapsed: float, rate: float) -> float:
	return maxf(elapsed - 1.0 / Engine.physics_ticks_per_second, 0.0) * rate


## Moves the player along a root-motion `path` (see PlayerModel.
## get_root_motion()) from clip time `from` to `to`, with the clip's forward
## pointing along `forward`. move_and_slide keeps collisions working: walls
## stop the movement. `reach` (m, -1 = no limit) caps how far forward the path
## carries the player; steps back after it still count from the cap.
func _follow_root_motion(path: PackedVector2Array, from: float, to: float, forward: Vector3, delta: float, reach: float = -1.0) -> void:
	var start := _path_offset(path, from)
	var end := _path_offset(path, to)
	if reach >= 0.0:
		start.y = minf(start.y, reach)
		end.y = minf(end.y, reach)
	var step := end - start
	var left := Vector3.UP.cross(forward)
	velocity = (forward * step.y + left * step.x) / delta
	move_and_slide()
	velocity = Vector3.ZERO


## Turns the player by a root-rotation `yaws` (see PlayerModel.get_root_yaw())
## at clip time `time`, relative to the attack direction. During a steered
## spin keep the last movement direction available for a roll after braking.
func _follow_root_rotation(yaws: PackedFloat32Array, time: float, update_facing := true) -> void:
	if yaws.is_empty():
		return
	var f := clampf(time * PlayerModel.ROOT_MOTION_FPS, 0.0, yaws.size() - 1)
	var i := int(f)
	var yaw := yaws[yaws.size() - 1] if i >= yaws.size() - 1 else lerpf(yaws[i], yaws[i + 1], f - i)
	pivot.basis = Basis(Vector3.UP, yaw) * Basis.looking_at(attack_direction)
	if update_facing:
		facing_direction = -pivot.basis.z


## Offset along a root-motion path at clip time `time` (interpolated).
static func _path_offset(path: PackedVector2Array, time: float) -> Vector2:
	if path.is_empty():
		return Vector2.ZERO
	var f := clampf(time * PlayerModel.ROOT_MOTION_FPS, 0.0, path.size() - 1)
	var i := int(f)
	if i >= path.size() - 1:
		return path[path.size() - 1]
	return path[i].lerp(path[i + 1], f - i)


func _show_attack() -> void:
	if is_node_ready():
		($Pivot/PlayerModel as PlayerModel).set_attack(is_attacking, attack_index, attack_count)

#endregion


#region Damage

func _poise_damage(kind: Impact) -> int:
	match kind:
		Impact.SLASH: return slash_poise
		Impact.FINISHER: return finisher_poise
		Impact.CHARGE: return charge_poise
		Impact.SLAM: return slam_poise
		_: return 0

func get_damage_percent(kind: Impact, travel := 0.0) -> int:
	match kind:
		Impact.SLASH:
			return slash_damage_percent
		Impact.FINISHER:
			return finisher_damage_percent
		Impact.CHARGE:
			# Allow for floating-point drift at exact distance boundaries.
			var tier := clampi(floori(travel / charge_distance * charge_damage_tiers + 0.00001), 0, charge_damage_tiers - 1)
			var low := mini(charge_min_damage_percent, charge_damage_percent)
			var high := maxi(charge_min_damage_percent, charge_damage_percent)
			return roundi(lerpf(low, high, float(tier) / (charge_damage_tiers - 1)))
		Impact.SLAM:
			return slam_damage_percent
		_:
			return 100


## Round the endpoints first so every integer shown in the tooltip can roll.
func get_damage_range(kind: Impact, travel := 0.0) -> Vector2i:
	var percent := get_damage_percent(kind, travel)
	return Vector2i(
		roundi(mini(base_damage_min, base_damage_max) * percent / 100.0),
		roundi(maxi(base_damage_min, base_damage_max) * percent / 100.0))


## Called only on the server, once for each enemy hit.
func roll_damage(kind: Impact, travel := 0.0) -> int:
	var bounds := get_damage_range(kind, travel)
	return randi_range(bounds.x, bounds.y)


## How far primary attacks reach (m); modifiers will apply here.
func get_primary_attack_distance() -> float:
	return primary_attack_distance


## Radius of the special attack's landing hit (m); modifiers will apply here.
func get_special_attack_distance() -> float:
	return special_attack_distance


## Unobstructed roll distance (m) displayed in the tooltip.
func get_dash_distance() -> float:
	return dash_distance


## Damages the enemies the current attack's hits (AttackHits) catch between
## clip times `from` and `to` (this tick). Server only: clients see the result
## through the enemies' health.
func _apply_attack_hits(from: float, to: float) -> void:
	if not multiplayer.is_server():
		return
	var clip := StringName(_attack_clips[attack_index])
	var hits := AttackHits.hits_for(clip)
	var knockback := knockback_finisher if combo_step == COMBO_FINISHER else knockback_slash
	_hit_enemies.resize(hits.size())
	for i in hits.size():
		var hit: Array = hits[i]
		if to < hit[0] or from > hit[1]:
			continue  # Window not open during this tick.
		for enemy in AttackHits.enemies_in_sector(get_tree(), global_position, attack_direction, get_primary_attack_distance(), hit[2], hit[3]):
			if not _hit_enemies[i].has(enemy):
				if _hit_enemies[i].is_empty():
					var side := attack_direction.cross(Vector3.UP)
					if combo_step == COMBO_FINISHER:
						_confirm_impact(Impact.FINISHER, attack_direction)
					else:
						_confirm_impact(Impact.SLASH, -side if combo_step == COMBO_OPENER else side)
				_hit_enemies[i][enemy] = true
				_blade_hit(enemy, global_position, knockback, clip, i, Impact.FINISHER if combo_step == COMBO_FINISHER else Impact.SLASH)


## The special attack lands: damages every enemy around the landing hit's
## centre, special_attack_offset ahead of the player.
func _apply_special_hit() -> void:
	if not multiplayer.is_server():
		return
	var centre := global_position + Vector3(attack_direction.x, 0.0, attack_direction.z).normalized() * special_attack_offset
	for enemy in AttackHits.enemies_in_sector(get_tree(), centre, attack_direction, get_special_attack_distance(), 0.0, 360.0):
		_blade_hit(enemy, centre, knockback_special, &"attack_jump", 0, Impact.SLAM)


func _blade_hit(enemy: Node3D, centre: Vector3, impulse: float, clip: StringName, hit: int, kind: Impact) -> void:
	var away := _away(centre, enemy, attack_direction)
	_deal_hit(enemy, away, impulse, kind, 0.0, clip, hit)


## Server only. Snapshot the bar before death can hide it. Ignored hits (e.g.
## an emerging Husk) leave health unchanged and must not show a number.
func _deal_hit(enemy: Node3D, away: Vector3, impulse: float, kind: Impact,
		travel := 0.0, clip: StringName = &"", hit := 0) -> void:
	var before: float = enemy.health
	var bar := enemy.get_node_or_null("HealthBar") as Node3D
	var anchor := bar.global_position if bar else enemy.global_position + Vector3.UP * AttackTargeting.height_of(enemy)
	var amount := roll_damage(kind, travel)
	if clip != &"" and enemy.has_method(&"take_slash"):
		enemy.take_slash(amount, away, impulse, global_position.y, clip, hit)
	else:
		enemy.take_damage(amount, away * impulse, kind)
	if enemy.health >= before:
		return
	if enemy is EnemyBody and not enemy.is_dead:
		enemy.damage_poise(_poise_damage(kind), impulse, kind)
	var drift := Vector3.ZERO
	if kind == Impact.SLASH:
		drift = Vector3.LEFT if combo_step == COMBO_OPENER else Vector3.RIGHT
	elif kind == Impact.CHARGE or kind == Impact.SLAM:
		drift = away
	if is_local():
		_rpc_damage_number(amount, anchor, kind, drift)
	elif Network.is_online():
		_rpc_damage_number.rpc_id(get_peer_id(), amount, anchor, kind, drift)


@rpc("authority", "call_remote", "reliable")
func _rpc_damage_number(amount: int, anchor: Vector3, kind: Impact, drift: Vector3) -> void:
	if is_local() and DisplayServer.get_name() != "headless":
		damage_dealt.emit(amount, anchor, kind, drift)


## Horizontal direction from `from` to `enemy`; `fallback` (flattened) when
## the enemy stands right on it.
static func _away(from: Vector3, enemy: Node3D, fallback: Vector3) -> Vector3:
	var away := enemy.global_position - from
	away.y = 0.0
	if away.length_squared() < 0.0001:
		away = Vector3(fallback.x, 0.0, fallback.z)
	return away.normalized() if away.length_squared() > 0.0 else Vector3.ZERO

#endregion
