class_name PlayerColors
## Player colors, one per player slot (shown as the ring at the player's feet
## while two or more players are in the arena).
## The server gives each player a free slot.
##
## Soft, slightly desaturated tones that sit well on the warm temple floor
## without glowing. The first three (the usual player count) are the easiest
## to tell apart: warm, cool, green.

const PALETTE: Array[Color] = [
	Color("#e8705f"),  # coral
	Color("#5fa8e8"),  # sky blue
	Color("#62c98f"),  # jade
	Color("#f0c35a"),  # amber
	Color("#a98be0"),  # lavender
	Color("#55c4bf"),  # teal
	Color("#ef9650"),  # tangerine
	Color("#e683b2"),  # rose
]


static func get_color(index: int) -> Color:
	if index < 0:
		return Color.WHITE
	return PALETTE[index % PALETTE.size()]
