extends OmniLight3D
## Flickers the brazier light with smooth noise. Each instance gets its own seed
## so neighbouring braziers don't pulse in sync.

@export var base_energy := 4.5
@export var flicker_amount := 1.2
@export var flicker_speed := 9.0
## How far (local units) the light wobbles, which makes shading on walls shift slightly.
@export var wobble := 0.03
## Optional decal (hot coals glow) whose emission pulses together with the light.
@export var glow_decal: Decal

var _noise := FastNoiseLite.new()
var _t := 0.0
var _origin: Vector3
var _decal_base_energy := 1.0


func _ready() -> void:
	_noise.seed = randi()
	_noise.frequency = 1.0
	_noise.fractal_octaves = 2
	_t = randf() * 100.0
	_origin = position
	if glow_decal:
		_decal_base_energy = glow_decal.emission_energy


func _process(delta: float) -> void:
	_t += delta * flicker_speed
	light_energy = base_energy + _noise.get_noise_1d(_t) * flicker_amount
	if glow_decal:
		# Coals react more gently than the flame: half the relative flicker.
		var rel := light_energy / base_energy
		glow_decal.emission_energy = _decal_base_energy * lerpf(1.0, rel, 0.5)
	position = _origin + Vector3(
		_noise.get_noise_2d(_t, 50.0),
		_noise.get_noise_2d(_t, 100.0) * 0.5,
		_noise.get_noise_2d(_t, 150.0)
	) * wobble
