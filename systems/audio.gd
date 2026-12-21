extends RefCounted

var game
var discovery: AudioStreamPlayer
var bite_player: AudioStreamPlayer

func _init(owner):
	game = owner
	bite_player = AudioStreamPlayer.new()
	bite_player.name = "BiteSignal"
	bite_player.bus = "Master"
	bite_player.volume_db = -12.0
	bite_player.stream = _make_bite_sound()
	game.add_child(bite_player)
	discovery = AudioStreamPlayer.new()
	discovery.stream = _make_bite_sound(392.0, 587.33)
	discovery.pitch_scale = 0.76
	discovery.volume_db = -18
	game.add_child(discovery)

func play_discovery() -> void:
	discovery.play()

func _make_bite_sound(low := 510.0, high := 650.0) -> AudioStreamWAV:
	# A short, soft two-note cue; no external asset is required for the prototype.
	const SAMPLE_RATE := 22050
	const NOTE_LENGTH := 0.12
	var samples := PackedByteArray()
	var count := int(SAMPLE_RATE * 0.30)
	samples.resize(count * 2)
	for i in count:
		var time = float(i) / SAMPLE_RATE
		var local_time = time if time < 0.15 else time - 0.15
		var frequency = low if time < 0.15 else high
		var envelope = sin(PI * local_time / NOTE_LENGTH) if local_time < NOTE_LENGTH else 0.0
		var sample = sin(TAU * frequency * local_time) * maxf(0.0, envelope) * 0.6
		samples.encode_s16(i * 2, int(sample * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = samples
	return stream

func play_bite() -> void:
	bite_player.play()

var knock: AudioStreamPlayer

func impact(strength: float) -> void:
	if not is_instance_valid(knock):
		knock = AudioStreamPlayer.new()
		game.add_child(knock)
		var clip := AudioStreamWAV.new()
		clip.mix_rate = 22050
		clip.format = AudioStreamWAV.FORMAT_16_BITS
		var samples := PackedByteArray()
		samples.resize(11024)
		for i in 5512:
			var t := i / 22050.0
			samples.encode_s16(i*2, int((sin(540*t)+0.4*sin(1090*t)+randf_range(-0.2,0.2))*17500*exp(-23*t)))
		clip.data = samples
		knock.stream = clip
	knock.volume_db = linear_to_db(strength)
	knock.play()
