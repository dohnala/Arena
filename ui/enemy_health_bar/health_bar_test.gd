extends Node3D
## Test scene for EnemyHealthBar: three dummies (small, medium, big) take
## random hits on their own, sometimes in fast bursts like a combo. Space
## hits all of them for 25. Dummies don't refill on their own and die at 0,
## so the test refills any dummy that gets low (below LOW_HEALTH) first.
## The game's follow camera chases a target that walks back and forth on
## physics ticks (like the player), to check that the bars stay locked to
## the dummies without jiggling.

## Refill dummies below this health: more than a burst (up to 30) and a
## Space hit (25) landing together can take.
const LOW_HEALTH := 60.0

var _timer := 0.5
var _time := 0.0


func _physics_process(delta: float) -> void:
	_time += delta
	$Target.position = Vector3(sin(_time * 0.5) * 5.0, 0, cos(_time * 0.35) * 2.0)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	var dummies := get_tree().get_nodes_in_group("enemies")
	for low: Dummy in dummies:
		if low.health < LOW_HEALTH:
			low.health = low.max_health
	var dummy: Dummy = dummies.pick_random()
	if randf() < 0.3:
		# A quick three-hit burst lands inside one trail delay.
		for i in 3:
			get_tree().create_timer(i * 0.12).timeout.connect(dummy.take_damage.bind(randf_range(5.0, 10.0)))
	else:
		dummy.take_damage(randf_range(8.0, 25.0))
	_timer = randf_range(0.6, 1.2)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		for dummy: Dummy in get_tree().get_nodes_in_group("enemies"):
			if dummy.health < LOW_HEALTH:
				dummy.health = dummy.max_health
			dummy.take_damage(25.0)
