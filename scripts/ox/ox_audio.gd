extends RefCounted
## Sounds of the tournament town, synthesized (no recordings): the herd's horn, the town bell, the crowd, the hoofbeat
## loop. Built from the same helpers as the feedback sounds in sfx_bank.gd, cached, deterministic.
## They are longer than the 0.9 s of the feedback cues, which is why they live here and not in sfx_bank.gd.

const BANK := preload("res://scripts/sfx_bank.gd")
const IDS := ["ox_horn", "bell_toll", "crowd_cheer", "hoof_beat"]

static var _cache: Dictionary = {}


static func stream(id: String) -> AudioStreamWAV:
	if not _cache.has(id):
		_cache[id] = _build(id)
	return _cache[id]


static func seconds(wav: AudioStreamWAV) -> float:
	return float(wav.data.size() / 2) / float(wav.mix_rate)


## Fade in over `attack` seconds (the synth's own attack is 2 ms, too hard for a horn or a crowd).
static func _swell(samples: PackedFloat32Array, attack: float) -> void:
	var count := int(attack * BANK.SAMPLE_RATE)
	for index in range(mini(count, samples.size())):
		samples[index] *= float(index) / float(maxi(1, count))


## One-pole low-pass on a noise burst: a "wash" of crowd noise.
static func _wash(duration: float, cutoff: float, seed_value: int) -> PackedFloat32Array:
	var count := int(BANK.SAMPLE_RATE * duration)
	var out := PackedFloat32Array()
	out.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var k := clampf(TAU * cutoff / float(BANK.SAMPLE_RATE), 0.0, 1.0)
	var state := 0.0
	for index in range(count):
		state += k * ((rng.randf() * 2.0 - 1.0) - state)
		out[index] = state
	return out


static func _envelope(samples: PackedFloat32Array, attack: float, hold: float, release: float) -> void:
	var rate := float(BANK.SAMPLE_RATE)
	for index in range(samples.size()):
		var t := float(index) / rate
		var gain := minf(1.0, t / maxf(0.001, attack))
		if t > hold:
			gain *= exp(-(t - hold) / maxf(0.001, release))
		samples[index] *= gain


static func _build(id: String) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	match id:
		"ox_horn":
			# A war horn: a low note and a fifth above it, brassy (strong 2nd harmonic), with a breath of noise.
			samples = BANK._burst(0.62, 147.0, 150.0, 0.05, 1.1, 41, 0.9)
			_swell(samples, 0.07)
			var second := BANK._burst(0.95, 196.0, 192.0, 0.05, 1.4, 42, 0.8)
			_swell(second, 0.06)
			BANK._mix(samples, second, 0.5, 1.0)
			BANK._mix(samples, BANK._burst(1.4, 73.5, 72.0, 0.02, 1.6, 43, 0.5), 0.0, 0.5)
		"bell_toll":
			# A bronze bell: a hum, the fundamental, the minor-third partial that gives bells their colour, and a few
			# higher partials that die faster. One strike, a long tail.
			var base := 196.0
			var partials := [[0.5, 0.7, 0.9, 1.0], [1.0, 1.0, 1.1, 2.0], [1.19, 0.55, 1.6, 3.0], [1.5, 0.35, 2.0, 4.0], [2.0, 0.5, 2.4, 5.0], [2.51, 0.25, 3.2, 6.0], [3.2, 0.15, 4.5, 7.0]]
			samples = BANK._burst(2.6, base * 0.5, base * 0.5, 0.0, 0.9, 50)
			for partial: Array in partials:
				BANK._mix(samples, BANK._burst(2.6, base * float(partial[0]), base * float(partial[0]), 0.0, float(partial[2]) * 1.6, 51 + int(partial[3])), 0.0, float(partial[1]))
			BANK._mix(samples, BANK._burst(0.05, 1800.0, 900.0, 0.8, 18.0, 60), 0.0, 0.5)
		"crowd_cheer":
			# A roar swelling up and fading: filtered noise plus a handful of detuned "oh" voices.
			samples = _wash(1.9, 1700.0, 70)
			BANK._scale(samples, 2.2)
			for voice in range(7):
				var voice_wav := BANK._burst(1.7, 260.0 + 37.0 * voice, 300.0 + 41.0 * voice, 0.12, 1.2, 71 + voice, 0.5)
				BANK._mix(samples, voice_wav, 0.05 * voice, 0.12)
			_envelope(samples, 0.22, 0.5, 0.55)
		"hoof_beat":
			# Two gallop cycles (three beats and a gap each) that loop seamlessly: a low drumming on packed earth.
			var cycle := PackedFloat32Array()
			cycle.resize(int(0.52 * BANK.SAMPLE_RATE))
			for beat in [[0.0, 1.0], [0.11, 0.85], [0.23, 0.95]]:
				BANK._mix(cycle, BANK._burst(0.14, 85.0, 42.0, 0.5, 7.0, 80 + int(float(beat[0]) * 100.0)), float(beat[0]), float(beat[1]))
			cycle.resize(int(0.52 * BANK.SAMPLE_RATE))
			samples = cycle.duplicate()
			samples.append_array(cycle)
			samples.append_array(cycle)
		_:
			samples = BANK._burst(0.05, 800.0, 800.0, 0.0, 6.0, 15)
	BANK._normalize(samples, 0.9)
	var wav := BANK._wav(samples)
	if id == "hoof_beat":
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav
