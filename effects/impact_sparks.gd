class_name ImpactSparks
extends GPUParticles3D
## Sparks flung out of a heavy strike: burst() throws a quick spray of tiny
## glowing streaks from the impact point, out and up at about 45 degrees,
## very fast; they burn out within a fraction of a second, orange to red.
## Each streak faces the camera, stretched along its flight. Left in the
## world where they were made (they don't follow the node). Motion: see
## impact_spark_process.gdshader; look: impact_spark.gdshader. Purely
## visual; off on the headless server.

const SPARK_SHADER := preload("res://assets/shaders/impact_spark.gdshader")
const MOTION_SHADER := preload("res://assets/shaders/impact_spark_process.gdshader")

## How many sparks one burst throws.
@export var spark_count := 40
## How long (s) a spark lives at most.
@export var spark_lifetime := 0.4
## Size (m) of a spark at full speed: its width and its length along the
## flight.
@export var spark_size := Vector2(0.05, 0.45)


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		emitting = false
		return
	emitting = false
	one_shot = true
	explosiveness = 1.0
	amount = spark_count
	lifetime = spark_lifetime
	local_coords = false
	visibility_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 8, 12))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var motion := ShaderMaterial.new()
	motion.shader = MOTION_SHADER
	process_material = motion
	var material := ShaderMaterial.new()
	material.shader = SPARK_SHADER
	var quad := QuadMesh.new()
	quad.size = spark_size
	quad.material = material
	draw_pass_1 = quad


## Throws a burst of sparks out of `point` (on the floor); a burst still in
## the air is cut short.
func burst(point: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or process_material == null:
		return
	global_position = point + Vector3(0, 0.05, 0)
	restart()
