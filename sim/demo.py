"""Oráculo entero de la demostración. Solo usa patrones matemáticos."""
from pathlib import Path
from random import Random

Q = 4096
MAX = 625
out = Path("build/demo")
out.mkdir(parents=True, exist_ok=True)

# Dos neuronas por entrada. ReLU(x - c) y ReLU(c - x).
center = [0, 0, 0, Q // 2, Q // 2]
gain = [Q, -Q // 2, Q // 4, Q // 2, -Q // 4]
w1, b1, w2 = [], [], []
for i in range(5):
    for sign in (1, -1):
        w1.extend(sign * Q if i == j else 0 for j in range(5))
        b1.append(-sign * center[i])
        w2.append(sign * gain[i])

for name, values in (("w1", w1), ("b1", b1), ("w2", w2), ("b2", [Q // 2])):
    (out / (name + ".hex")).write_text("".join(f"{x & 0x3ffff:05x}\n" for x in values))


def feedback(value):
    return (value * Q + MAX // 2) // MAX


# La referencia evalúa una función afín sin reproducir la red de sumadores.
rng = Random(42)
seq = [(0, 0, 0), (1023, 0, 624), (0, 1023, 0), (512, 512, 312)]
seq += [(rng.randrange(1024), rng.randrange(1024), rng.randrange(MAX)) for _ in range(256)]
z1, z2, previous = 0, 0, feedback(362)
seen = set()
with (out / "vectors.txt").open("w") as f:
    for ref, adc, duty in seq:
        e = (ref - adc) * 4
        u = feedback(duty)
        x = [e, z1, z2, u, previous]
        value = Q // 2 + (sum((v - c) * g for v, c, g in zip(x, center, gain)) + Q // 2) // Q
        clamped = max(0, min(value, 95 * Q // 100))
        output = min(593, (clamped * MAX + Q // 2) // Q)
        print(ref, adc, duty, output, file=f)
        seen.add(output)
        z1, z2, previous = e, z1, u
assert {0, 593} <= seen and len(seen) > 50
