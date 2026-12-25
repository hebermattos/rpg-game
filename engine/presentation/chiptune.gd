extends RefCounted
## Render a bounded, data-driven chiptune score once into a looping PCM stream.

const SAMPLE_RATE := 22050

static func render(score: Dictionary) -> AudioStreamWAV:
	var melody: Array = score.get("melody", [])
	var bass: Array = score.get("bass", [])
	if melody.is_empty() or bass.is_empty():
		return null
	var step := int(round(float(SAMPLE_RATE) * 30.0 / float(score.get("bpm", 120))))
	var count := step * melody.size()
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var tick := int(i / float(step))
		var local := i % step
		var t := float(local) / SAMPLE_RATE
		var envelope := minf(1.0, float(local) / 100.0) * minf(1.0, float(step - local - 1) / 500.0)
		var lead := _voice(int(melody[tick]), t, 0.25)
		var low := _voice(int(bass[tick % bass.size()]), t, 0.5)
		var harmony := _voice(int(melody[tick]) - 12 if int(melody[tick]) > 0 else 0, t, 0.125)
		var sample := int((lead * 0.44 + low * 0.30 + harmony * 0.10) * envelope * 32767.0)
		data.encode_s16(i * 2, sample)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = count
	return stream

static func _voice(note: int, time: float, duty: float) -> float:
	if note <= 0:
		return 0.0
	var frequency := 440.0 * pow(2.0, (note - 69) / 12.0)
	return 1.0 if fposmod(time * frequency, 1.0) < duty else -1.0
