class_name Puff
## One-off bursts of particles that clean up after themselves: a creature falling
## apart, silt, ink, broken rock.

static var _bubble_texture: GradientTexture2D
static var _blob_texture: GradientTexture2D

const SILT := Color(0.75, 0.8, 0.85)
const FADE_MARGIN := 0.4  # how long after its particles are gone it's removed


## A burst of little squares flying apart. `half` is the size of what bursts.
static func pop(parent: Node, at: Vector2, color: Color, amount: int, half := Vector2(4, 4)) -> void:
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = 0.8
	p.spread = 180.0
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 150.0
	p.damping_min = 150.0
	p.damping_max = 250.0
	p.gravity = Vector2(0, -20)
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = half
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([color, Color(color, 0.0)])
	p.color_ramp = ramp
	burst(p, parent, at)


## Bits of rock: thrown out, slowed down at once, then they sink.
static func rubble(parent: Node, at: Vector2, color: Color, amount: int, half := Vector2(4, 4)) -> void:
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = 1.3
	p.z_index = -1  # it settles behind the edge of the ground
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	ramp.colors = PackedColorArray([color, color, Color(color, 0.0)])
	p.color_ramp = ramp
	p.spread = 180.0
	p.initial_velocity_min = 50.0
	p.initial_velocity_max = 170.0
	p.gravity = Vector2(0, 150)
	p.damping_min = 110.0
	p.damping_max = 135.0
	p.scale_amount_min = 2.0
	p.scale_amount_max = 5.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = half
	burst(p, parent, at)


## A small cloud of silt off the ground: it spreads, then hangs there for a while.
static func silt(parent: Node, at: Vector2, amount: int, half := Vector2(8, 2)) -> void:
	var p := CPUParticles2D.new()
	style_silt(p)
	p.amount = amount
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = half
	burst(p, parent, at)


static func style_silt(p: CPUParticles2D) -> void:
	p.texture = blob()
	p.lifetime = 1.3
	p.direction = Vector2.UP
	p.spread = 80.0
	p.gravity = Vector2(0, -4)
	p.initial_velocity_min = 15.0
	p.initial_velocity_max = 75.0
	p.damping_min = 70.0
	p.damping_max = 110.0
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.55
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(SILT, 0.4), Color(SILT, 0.0)])
	p.color_ramp = ramp


## Bubbles left behind by something fast. Switch `emitting` on and off.
static func trail(on: Node2D) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	style_bubbles(p)
	p.amount = 14
	p.lifetime = 0.8
	p.local_coords = false
	p.emitting = false
	on.add_child(p)
	return p


## A few air bubbles wobbling up.
static func bubbles(parent: Node, at: Vector2, amount: int, half := Vector2(4, 4)) -> void:
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = 1.1
	p.explosiveness = 0.95
	style_bubbles(p)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = half
	burst(p, parent, at)


static func style_bubbles(p: CPUParticles2D) -> void:
	p.texture = _bubble()
	p.direction = Vector2(0, -1)
	p.spread = 50.0
	p.gravity = Vector2(0, -90)
	p.initial_velocity_min = 5.0
	p.initial_velocity_max = 35.0
	p.damping_min = 10.0
	p.damping_max = 30.0
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.7
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(0.75, 0.92, 1.0, 0.7), Color(0.75, 0.92, 1.0, 0.0)])
	p.color_ramp = ramp


## A small ring, bright at the edge.
static func _bubble() -> Texture2D:
	if _bubble_texture == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.55, 0.75, 0.9, 1.0])
		gradient.colors = PackedColorArray([Color(1, 1, 1, 0.15), Color(1, 1, 1, 0.2), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0.0)])
		_bubble_texture = GradientTexture2D.new()
		_bubble_texture.gradient = gradient
		_bubble_texture.fill = GradientTexture2D.FILL_RADIAL
		_bubble_texture.fill_from = Vector2(0.5, 0.5)
		_bubble_texture.fill_to = Vector2(1.0, 0.5)
		_bubble_texture.width = 12
		_bubble_texture.height = 12
	return _bubble_texture


## A soft round blob, for silt and ink.
static func blob() -> Texture2D:
	if _blob_texture == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)])
		_blob_texture = GradientTexture2D.new()
		_blob_texture.gradient = gradient
		_blob_texture.fill = GradientTexture2D.FILL_RADIAL
		_blob_texture.fill_from = Vector2(0.5, 0.5)
		_blob_texture.fill_to = Vector2(0.5, 0.0)
		_blob_texture.width = 32
		_blob_texture.height = 32
	return _blob_texture


## Sets off particles once, all together, and removes them when they're done.
static func burst(p: CPUParticles2D, parent: Node, at: Vector2) -> void:
	p.one_shot = true
	p.explosiveness = maxf(p.explosiveness, 0.95)
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.get_tree().create_timer(p.lifetime + FADE_MARGIN, false).timeout.connect(p.queue_free)


## The same for particles that are part of a scene that's about to go.
static func scatter(bits: CPUParticles2D) -> void:
	var at := bits.global_position
	var room := bits.get_parent().get_parent()
	bits.get_parent().remove_child(bits)
	burst(bits, room, at)
