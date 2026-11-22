class_name AudioStreams
extends RefCounted

static func one_shot(stream: AudioStream) -> AudioStream:
	if stream == null:
		return null
	var copy := stream.duplicate() as AudioStream
	if copy is AudioStreamOggVorbis or copy is AudioStreamMP3:
		copy.loop = false
	elif copy is AudioStreamWAV:
		copy.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return copy
