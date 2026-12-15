extends RefCounted

var previous := [Vector3.ZERO, Vector3.ZERO]
var speed := [0.0, 0.0]
var wet := [0.0, 0.0]
var charge := [0.0, 0.0]
var direction := [0, 0]
var sounds := {}
var drops := {}

func sample(game, oar: Node3D, side: int, pull: float, depth: float, held: bool, sampled: bool, dt: float) -> float:
	var tip := oar.get_node("BladeTip") as Node3D
	var point: Vector3 = game.boat_hull.to_local(tip.global_position)
	var velocity := 0.0
	if held and sampled and dt > 0 and dt <= 0.1:
		velocity = clampf((point.z - previous[side].z) / dt, -4, 4)
	previous[side] = point
	var acceleration := clampf((absf(pull) - speed[side]) / maxf(dt, 0.01), 0, 6)
	speed[side] = absf(pull)
	var immersion := 0.0
	for i in 6:
		var pos := tip.global_position + oar.global_basis.y * (0.36 * (i + 0.5) / 6.0)
		immersion += clampf((game._water_height(pos.x, pos.z) - pos.y) / game.tuning.water_depth, 0, 1) / 6.0
	var entering: bool = wet[side] == 0 and immersion > 0
	var leaving: bool = wet[side] > 0 and immersion == 0
	wet[side] = immersion if depth > 0 else 0.0
	var visual := oar.get_node("PaddleVisual") as Node3D
	var feather := held and depth <= 0.02 and velocity < -0.02
	visual.rotation.y = lerp_angle(visual.rotation.y, PI/2 if feather else 0.0, 1-exp(-14*dt))
	var effort := clampf(velocity * (0.52 + acceleration * 0.035), -1, 1)
	if held and (entering or leaving or absf(effort)*immersion > 0.12):
		splash(oar, side, maxf(0.18, absf(effort)), entering or leaving)
	if not held or wet[side] <= 0:
		direction[side] = 0
		return 0
	if absf(velocity) > 0.15 and not game.tuning_open:
		if direction[side] != int(signf(velocity)):
			direction[side] = int(signf(velocity))
			charge[side] = 0.0
		var cost := minf(0.3 - charge[side], maxf(0.1 - charge[side], absf(effort) * dt * 0.55))
		charge[side] += cost
		game.energy = maxf(0, game.energy - cost)
	return effort * wet[side] * game.tuning.stroke_direction

func braking(game, side: int) -> float:
	var relative: float = game.boat_velocity.dot(game.boat_hull.global_basis.z)
	relative += game.boat_yaw_velocity * (-1 if side == 0 else 1) * game.tuning.oar_width
	return -clampf(relative * 0.055, -0.25, 0.25) * wet[side]

func splash(oar: Node3D, side: int, intensity: float, burst: bool) -> void:
	if not sounds.has(side):
		var player := AudioStreamPlayer3D.new()
		var wav := AudioStreamWAV.new()
		var samples := PackedByteArray()
		samples.resize(12000)
		var noise := 0.0
		for i in 6000:
			noise = lerpf(noise, randf_range(-1,1), 0.18)
			samples.encode_s16(i*2, int(noise * 26000 * sin(PI*i/6000.0)))
		wav.data = samples
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = 22050
		player.stream = wav
		oar.add_child(player)
		sounds[side] = player
		var spray := CPUParticles3D.new()
		spray.emitting = false
		spray.one_shot = true
		spray.amount = 14
		spray.lifetime = 0.38
		spray.explosiveness = 0.9
		spray.local_coords = false
		spray.direction = Vector3.UP
		spray.initial_velocity_min = 0.7
		spray.initial_velocity_max = 2.0
		spray.gravity = Vector3.DOWN * 9.81
		var bead := SphereMesh.new()
		bead.radius = 0.012
		bead.height = 0.03
		bead.radial_segments = 6
		bead.rings = 3
		spray.mesh = bead
		oar.add_child(spray)
		drops[side] = spray
	var sound: AudioStreamPlayer3D = sounds[side]
	var spray: CPUParticles3D = drops[side]
	sound.global_position = oar.get_node("BladeTip").global_position
	sound.global_position.y = oar.get_parent().global_position.y - 0.08
	sound.volume_db = linear_to_db(intensity * 0.6)
	if not sound.playing: sound.play()
	if burst:
		spray.global_transform = Transform3D(Basis.IDENTITY, sound.global_position)
		spray.restart()
		spray.emitting = true
