class_name EnemyAttack
extends Resource
## One attack an enemy can make (an "ability"): the animations it plays (one
## chosen by the enemy), Warrior pain and contact sounds, damage and cooldown.
## EnemyBody supplies the default reach and arc. When the hit
## lands is each clip's "hit_time" metadata.

## Names in the enemy's animation library. Husk picks at random. Ravager
## alternates the two swipe clips and has a separate single-clip jump.
@export var clips: Array[StringName] = []
## Choose the Warrior's heavy pain voice independently of rolled damage.
@export var heavy_reaction := false
## Damage of a hit: a whole number from damage_min to damage_max.
@export_range(0, 100, 1, "or_greater") var damage_min := 2
@export_range(0, 100, 1, "or_greater") var damage_max := 4
## Seconds from the end of this attack (finished or interrupted) until it
## can be used again.
@export_range(0.0, 60.0, 0.1, "or_greater", "suffix:s") var cooldown := 3.0
## Played at the Warrior by every viewer on each confirmed hit of this attack
## (sent with the blood event). Empty: the hit makes no sound of its own.
@export var hit_sound: AudioStream
## Optional second contact. EnemyBody alternates per successful strike.
@export var alternate_hit_sound: AudioStream


## Damage for one hit.
func roll_damage() -> int:
	return randi_range(mini(damage_min, damage_max), maxi(damage_min, damage_max))
