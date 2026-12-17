extends Node

const RATE := 24000
var voice := AudioStreamPlayer.new()
var passes: Array[AudioStreamWAV] = []

# Bake both directions together. Playback needs no per-frame audio synthesis.
func prepare(warning_seconds: float, live_seconds: float) -> void:
	if not voice.get_parent(): add_child(voice)
	voice.volume_db = -16.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 627
	var count := ceili((warning_seconds + live_seconds) * RATE)
	var forward := PackedByteArray()
	var reverse := PackedByteArray()
	forward.resize(count * 4)
	reverse.resize(count * 4)
	var phase := 0.0
	var slow := 0.0
	var fast := 0.0
	for i in count:
		var t := float(i) / RATE
		var u := t - warning_seconds
		var noise := rng.randf_range(-1.0, 1.0)
		slow += (noise - slow) * 0.065
		fast += (noise - fast) * 0.61
		var hiss := fast - slow
		var sound := 0.0
		var pan := 0.0
		if u < 0.0:
			var charge := t / warning_seconds
			phase += TAU * (116.0 + 383.0 * charge * charge) / RATE
			var swell := smoothstep(0.0, 0.5, charge) * smoothstep(0.0, 0.04, -u)
			sound = (0.14 * sin(phase) + 0.08 * sin(phase * 2.01) + 0.16 * slow) * swell
			sound += 0.13 * sin(phase * 0.5) * swell * charge
		else:
			var progress := u / live_seconds
			var pass_by := exp(-58.0 * pow(progress - 0.5, 2))
			var crack := exp(-u * 16.0)
			var rush := smoothstep(0.32, 0.68, progress)
			pan = 0.78 * (2.0 * rush - 1.0)
			phase += TAU * (105.0 + 235.0 * crack + 31.0 * (1.0 - rush)) / RATE
			var hum := 0.36 * sin(phase) + 0.16 * sin(phase * 2.012 + 1.7 * sin(phase * 0.49))
			sound = hum + 0.42 * slow + hiss * (0.19 + 0.42 * pass_by + 0.62 * crack)
			sound = tanh(sound) * (0.54 + 0.38 * pass_by + 0.4 * crack)
			sound *= smoothstep(0.0, 0.006, u) * smoothstep(0.0, 0.24, live_seconds - u)
		var left := roundi(sound * sqrt(1.0 - pan) * 23000.0)
		var right := roundi(sound * sqrt(1.0 + pan) * 23000.0)
		forward.encode_s16(i * 4, left)
		forward.encode_s16(i * 4 + 2, right)
		reverse.encode_s16(i * 4, right)
		reverse.encode_s16(i * 4 + 2, left)
	passes.clear()
	for data in [forward, reverse]:
		var stream := AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = RATE
		stream.stereo = true
		stream.data = data
		passes.append(stream)

func trigger(side: float) -> void:
	voice.stream = passes[0 if side > 0.0 else 1]
	voice.play()

func stop() -> void:
	voice.stop()
