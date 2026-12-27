#!/usr/bin/env python3
"""Génère les 8 boucles d'ambiance de Bruine en WAV PCM.

Bibliothèque standard uniquement (wave, math, random, struct, os).
Les fichiers produits vivent dans assets/sounds/ et ne sont PAS versionnés
(voir .gitignore) : la CI les régénère avant le build, et en local un
simple `python3 tools/generate_sounds.py` suffit.

Chaque boucle fait DURATION secondes, mono 16 bits à SAMPLE_RATE Hz.
Pour boucler sans clic, on génère DURATION + FADE secondes puis on
recouvre la queue sur la tête en fondu croisé : le dernier échantillon
enchaîne alors exactement sur le premier dans le flux généré.

Ce sont des bruits filtrés de synthèse, libres de droits, en attendant
de vraies boucles (Moodist ou enregistrements propres) déposées en local.
"""

import math
import os
import random
import struct
import wave

SAMPLE_RATE = 22050
DURATION = 20.0  # secondes par boucle
FADE = 1.0  # secondes de fondu croisé aux extrémités
PEAK = 0.8  # amplitude max après normalisation

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                       "..", "assets", "sounds")


# ---------------------------------------------------------------- filtres

def lowpass(samples, coeff):
    """Passe-bas un pôle ; coeff proche de 1 = très sourd."""
    out = []
    y = 0.0
    for x in samples:
        y += (1.0 - coeff) * (x - y)
        out.append(y)
    return out


def highpass(samples, coeff):
    """Passe-haut grossier : signal moins sa version passe-bas."""
    low = lowpass(samples, coeff)
    return [x - y for x, y in zip(samples, low)]


def white(rng, n):
    return [rng.uniform(-1.0, 1.0) for _ in range(n)]


def pinkish(rng, n):
    """Bruit rose approché : blanc passé dans plusieurs passe-bas."""
    base = white(rng, n)
    mixed = [0.0] * n
    for coeff, weight in ((0.90, 0.5), (0.97, 0.3), (0.995, 0.2)):
        layer = lowpass(base, coeff)
        for i in range(n):
            mixed[i] += weight * layer[i]
    return mixed


def brown(rng, n):
    """Bruit brun : intégrale fuyante du blanc, très grave."""
    out = []
    y = 0.0
    for _ in range(n):
        y = 0.98 * y + 0.02 * rng.uniform(-1.0, 1.0)
        out.append(y * 8.0)
    return out


def lfo_gain(samples, cycles, depth, phase=0.0):
    """Modulation d'amplitude lente, nombre entier de cycles sur la
    durée totale pour rester bouclable."""
    n = len(samples)
    return [x * (1.0 - depth + depth * (0.5 + 0.5 * math.sin(
        2.0 * math.pi * cycles * i / n + phase)))
        for i, x in enumerate(samples)]


def add_burst(samples, start, length, fn):
    """Ajoute fn(t) sur [start, start+length) échantillons, borné."""
    for k in range(length):
        i = start + k
        if 0 <= i < len(samples):
            samples[i] += fn(k / SAMPLE_RATE)


# ---------------------------------------------------------------- recettes

def make_rain(rng, n):
    """Pluie convaincante : fond rose sourd (pas de blanc brut, qui sonne
    comme un souffle), crépitement dense de gouttes discrètes par-dessus,
    quelques gouttes proches plus nettes, intensité qui respire lentement.
    """
    # Fond : bruit rose passe-bas, grave et mat, comme la pluie lointaine.
    body = lowpass(pinkish(rng, n), 0.82)
    out = [1.6 * x for x in body]
    # Voile aigu très atténué, juste de l'air, pas du souffle blanc.
    veil = lowpass(highpass(white(rng, n), 0.90), 0.65)
    out = [a + 0.05 * b for a, b in zip(out, veil)]

    # Gouttes : milliers d'impacts brefs à décroissance exponentielle,
    # amplitudes et durées variées ; c'est ce grain qui fait « pluie ».
    drops = int(n / SAMPLE_RATE * 140)  # ~140 impacts/seconde
    for _ in range(drops):
        start = rng.randrange(0, n - SAMPLE_RATE // 10)
        length = int(rng.uniform(0.003, 0.014) * SAMPLE_RATE)
        amp = rng.uniform(0.02, 0.16) * rng.choice((-1.0, 1.0))
        tau = rng.uniform(0.001, 0.004)
        # Bruit pré-généré : rng dans la closure serait réévalué par
        # échantillon de façon non reproductible d'un appel à l'autre.
        noise = [rng.uniform(-1.0, 1.0) for _ in range(length)]

        def drop(t, amp=amp, tau=tau, noise=noise):
            k = min(int(t * SAMPLE_RATE), len(noise) - 1)
            return amp * math.exp(-t / tau) * noise[k]

        add_burst(out, start, length, drop)

    # Gouttes proches occasionnelles : petit « plip » sinusoïdal descendant.
    for _ in range(int(n / SAMPLE_RATE * 2)):
        start = rng.randrange(SAMPLE_RATE // 2, n - SAMPLE_RATE // 2)
        f0 = rng.uniform(900.0, 1900.0)
        length = int(rng.uniform(0.03, 0.08) * SAMPLE_RATE)
        amp = rng.uniform(0.015, 0.05)
        tau = rng.uniform(0.012, 0.03)

        def plip(t, f0=f0, amp=amp, tau=tau):
            freq = f0 * (1.0 - 0.35 * min(1.0, t / 0.05))
            return amp * math.exp(-t / tau) * math.sin(
                2.0 * math.pi * freq * t)

        add_burst(out, start, length, plip)

    # Respiration lente : averses qui montent et retombent.
    out = lfo_gain(out, cycles=2, depth=0.35)
    out = lfo_gain(out, cycles=5, depth=0.15, phase=0.9)
    return out


def make_waves(rng, n):
    body = lowpass(pinkish(rng, n), 0.94)
    # Houle : 2 vagues sur la boucle, creux marqués.
    return lfo_gain(body, cycles=2, depth=0.85)


def make_forest(rng, n):
    out = lowpass(pinkish(rng, n), 0.90)
    out = lfo_gain(out, cycles=3, depth=0.35)
    # Gazouillis épars : balayages sinusoïdaux courts, loin des bords.
    for _ in range(14):
        start = rng.randrange(SAMPLE_RATE, n - 2 * SAMPLE_RATE)
        f0 = rng.uniform(2400.0, 4200.0)
        f1 = f0 * rng.uniform(0.7, 1.4)
        length = int(rng.uniform(0.12, 0.30) * SAMPLE_RATE)
        amp = rng.uniform(0.04, 0.10)

        def chirp(t, f0=f0, f1=f1, length=length, amp=amp):
            frac = t * SAMPLE_RATE / length
            freq = f0 + (f1 - f0) * frac
            env = math.sin(math.pi * frac) ** 2
            return amp * env * math.sin(2.0 * math.pi * freq * t)

        add_burst(out, start, length, chirp)
    return out


def make_fire(rng, n):
    out = lowpass(brown(rng, n), 0.85)
    out = [0.8 * x for x in out]
    # Crépitements : impulsions brèves à décroissance rapide.
    for _ in range(160):
        start = rng.randrange(SAMPLE_RATE // 2, n - SAMPLE_RATE // 2)
        length = int(rng.uniform(0.005, 0.05) * SAMPLE_RATE)
        amp = rng.uniform(0.1, 0.55) * rng.choice((-1.0, 1.0))
        tau = rng.uniform(0.002, 0.012)

        def crackle(t, amp=amp, tau=tau):
            return amp * math.exp(-t / tau) * rng.uniform(-1.0, 1.0)

        add_burst(out, start, length, crackle)
    return out


def make_wind(rng, n):
    body = lowpass(pinkish(rng, n), 0.96)
    out = lfo_gain(body, cycles=3, depth=0.75)
    out = lfo_gain(out, cycles=7, depth=0.30, phase=1.3)
    return out


def make_cafe(rng, n):
    # Brouhaha : bruit grave modulé comme des voix indistinctes.
    body = lowpass(brown(rng, n), 0.90)
    out = lfo_gain(body, cycles=11, depth=0.45)
    out = lfo_gain(out, cycles=5, depth=0.35, phase=0.7)
    # Tasses occasionnelles : sinusoïde aiguë très brève.
    for _ in range(8):
        start = rng.randrange(SAMPLE_RATE, n - SAMPLE_RATE)
        freq = rng.uniform(2600.0, 3800.0)
        length = int(0.25 * SAMPLE_RATE)

        def clink(t, freq=freq):
            return 0.05 * math.exp(-t / 0.05) * math.sin(
                2.0 * math.pi * freq * t)

        add_burst(out, start, length, clink)
    return out


def make_night(rng, n):
    out = [0.35 * x for x in lowpass(pinkish(rng, n), 0.93)]
    # Grillons : trains d'impulsions sinusoïdales à ~4,2 kHz.
    for voice in range(3):
        freq = 4000.0 + 350.0 * voice
        period = rng.uniform(0.9, 1.6)
        t = rng.uniform(1.0, 2.0)
        while t < DURATION - 1.0:
            start = int(t * SAMPLE_RATE)
            length = int(0.35 * SAMPLE_RATE)
            amp = rng.uniform(0.03, 0.06)

            def cricket(tt, freq=freq, amp=amp):
                pulse = 0.5 + 0.5 * math.sin(2.0 * math.pi * 22.0 * tt)
                env = min(1.0, tt / 0.05, max(0.0, (0.35 - tt) / 0.05))
                return amp * env * pulse * math.sin(
                    2.0 * math.pi * freq * tt)

            add_burst(out, start, length, cricket)
            t += period * rng.uniform(0.85, 1.2)
    return out


def make_train(rng, n):
    body = lowpass(brown(rng, n), 0.80)
    out = [0.7 * x for x in body]
    # Ronronnement grave + « ta-tam » rythmé des bogies.
    beat = 0.85  # secondes entre deux groupes de chocs
    t = 0.4
    while t < DURATION - 0.5:
        for offset in (0.0, 0.16):
            start = int((t + offset) * SAMPLE_RATE)
            length = int(0.12 * SAMPLE_RATE)

            def thump(tt):
                return 0.35 * math.exp(-tt / 0.035) * math.sin(
                    2.0 * math.pi * 58.0 * tt)

            add_burst(out, start, length, thump)
        t += beat
    hum = [0.05 * math.sin(2.0 * math.pi * 55.0 * i / SAMPLE_RATE)
           for i in range(n)]
    return [a + b for a, b in zip(out, hum)]


RECIPES = {
    "rain": make_rain,
    "waves": make_waves,
    "forest": make_forest,
    "fire": make_fire,
    "wind": make_wind,
    "cafe": make_cafe,
    "night": make_night,
    "train": make_train,
}


# ---------------------------------------------------------------- écriture

def loopify(samples, fade_len):
    """Recouvre la queue sur la tête : boucle sans clic."""
    n = len(samples) - fade_len
    out = list(samples[:n])
    for i in range(fade_len):
        w = i / fade_len
        out[i] = samples[i] * w + samples[i + n] * (1.0 - w)
    return out


def write_wav(path, samples):
    peak = max(abs(x) for x in samples) or 1.0
    gain = PEAK / peak
    frames = b"".join(
        struct.pack("<h", int(max(-1.0, min(1.0, x * gain)) * 32767))
        for x in samples)
    with wave.open(path, "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(SAMPLE_RATE)
        wav.writeframes(frames)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    total = int((DURATION + FADE) * SAMPLE_RATE)
    fade_len = int(FADE * SAMPLE_RATE)
    for name, recipe in RECIPES.items():
        # Graine stable d'une exécution à l'autre (pas hash(), randomisé).
        rng = random.Random(sum(name.encode()) * 7919)
        samples = loopify(recipe(rng, total), fade_len)
        path = os.path.normpath(os.path.join(OUT_DIR, name + ".wav"))
        write_wav(path, samples)
        print(f"{path} : {os.path.getsize(path)} octets")


if __name__ == "__main__":
    main()
