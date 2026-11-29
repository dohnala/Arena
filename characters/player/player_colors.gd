class_name PlayerColors
## Capsule colors, one per player slot. The server gives each player a free slot.

const PALETTE: Array[Color] = [
	Color(0.90, 0.25, 0.22),  # red
	Color(0.22, 0.52, 0.92),  # blue
	Color(0.30, 0.78, 0.35),  # green
	Color(0.95, 0.75, 0.20),  # yellow
	Color(0.68, 0.35, 0.88),  # purple
	Color(0.20, 0.80, 0.80),  # cyan
	Color(0.95, 0.50, 0.15),  # orange
	Color(0.92, 0.45, 0.70),  # pink
]


static func get_color(index: int) -> Color:
	if index < 0:
		return Color.WHITE
	return PALETTE[index % PALETTE.size()]
