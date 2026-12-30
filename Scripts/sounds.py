"""Generate the three original, non-musical UI effects bundled with PoseStore."""
import math
from pathlib import Path
import struct
import wave

rate = 44100
for name, seconds, start, end, decay in [
    ("tap", .064, 1580, 690, 105),
    ("success", .255, 660, 1440, 23),
    ("warning", .166, 510, 270, 34),
]:
    filename = Path(__file__).resolve().parents[1] / "App" / ("pose-" + name + ".wav")
    phase = 0
    frames = bytearray()
    for i in range(round(rate * seconds)):
        t = i / rate
        hz = end + (start - end) * math.exp(-t * decay * 1.8)
        phase += 2 * math.pi * hz / rate
        envelope = (1 - math.exp(-t * 950)) * math.exp(-decay * t) * min(1, (seconds-t)*200)
        sample = math.sin(phase) + .17 * math.sin(phase * 2.37) * math.exp(-55*t)
        frames.extend(struct.pack("<h", round(8800 * sample * envelope)))
    with wave.open(str(filename), "wb") as out:
        out.setparams((1, 2, rate, 0, "NONE", ""))
        out.writeframes(frames)
