class_name EnemyAttack
extends Resource
## One attack an enemy can make (an "ability"): the animations it plays (one
## picked at random each time), how hard it hits and how often it can be used.
## Where it reaches is the enemy's (see TempleHusk.attack_radius); when it
## lands is each clip's "hit_time" metadata.

## Clips (names in the enemy's animation library) this attack plays; one at
## random per attack.
@export var clips: Array[StringName] = []
## Damage of a hit: a whole number from damage_min to damage_max.
@export_range(0, 100, 1, "or_greater") var damage_min := 2
@export_range(0, 100, 1, "or_greater") var damage_max := 4
## Seconds from the end of this attack (finished or interrupted) until it
## can be used again.
@export_range(0.0, 60.0, 0.1, "or_greater", "suffix:s") var cooldown := 3.0


## Damage for one hit.
func roll_damage() -> int:
	return randi_range(mini(damage_min, damage_max), maxi(damage_min, damage_max))
