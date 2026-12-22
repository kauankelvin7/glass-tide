#!/usr/bin/env python3
"""
Glass Tide (v1.0 M5) — Deterministic Procedural DSP Audio Synthesizer.
Pure Python standard library (math, wave, struct, random) + ffmpeg OGG conversion.
Zero AI audio assets. Fixed seed = 42. All peaks strictly <= -1.0 dBFS.
"""

import math
import os
import random
import struct
import subprocess
import wave

SAMPLE_RATE = 44100
TARGET_PEAK_DB = -1.2  # Strictly <= -1.0 dBFS ceiling
TARGET_PEAK_LIN = 10.0 ** (TARGET_PEAK_DB / 20.0)
ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT_DIR, "assets", "audio")


def clamp(v: float, lo: float = -1.0, hi: float = 1.0) -> float:
    return lo if v < lo else (hi if v > hi else v)


def soft_clip(x: float, drive: float = 1.0) -> float:
    return math.tanh(x * drive) / math.tanh(drive) if drive > 0.01 else x


def normalize_peak(samples: list[float], target_db: float = TARGET_PEAK_DB) -> list[float]:
    peak = max((abs(s) for s in samples), default=0.0)
    if peak < 1e-9:
        return samples
    target = 10.0 ** (target_db / 20.0)
    gain = min(target / peak, 10.0)
    return [s * gain for s in samples]


def normalize_rms(samples: list[float], target_rms_db: float, max_peak_db: float = -1.2) -> list[float]:
    rms = math.sqrt(sum(s * s for s in samples) / max(1, len(samples)))
    if rms < 1e-9:
        return samples
    target_rms = 10.0 ** (target_rms_db / 20.0)
    gain = target_rms / rms
    peak = max((abs(s) for s in samples), default=0.0)
    max_peak = 10.0 ** (max_peak_db / 20.0)
    if peak * gain > max_peak:
        gain = max_peak / peak
    return [s * gain for s in samples]


def measure_db(samples: list[float]) -> tuple[float, float]:
    peak = max((abs(s) for s in samples), default=1e-9)
    rms = math.sqrt(sum(s * s for s in samples) / max(1, len(samples)))
    peak_db = 20.0 * math.log10(max(peak, 1e-9))
    rms_db = 20.0 * math.log10(max(rms, 1e-9))
    return peak_db, rms_db


def write_wav_and_ogg(name: str, samples: list[float]) -> tuple[float, float]:
    os.makedirs(OUT_DIR, exist_ok=True)
    wav_path = os.path.join(OUT_DIR, f"{name}.wav")
    ogg_path = os.path.join(OUT_DIR, f"{name}.ogg")

    peak_db, rms_db = measure_db(samples)
    assert peak_db <= -1.0 + 1e-6, f"{name} exceeded -1.0 dBFS ceiling ({peak_db:.2f} dBFS)"

    pcm = bytearray()
    for s in samples:
        iv = int(round(clamp(s, -1.0, 1.0) * 32767.0))
        pcm.extend(struct.pack("<h", iv))

    with wave.open(wav_path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(pcm)

    subprocess.run(
        ["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path, "-c:a", "libvorbis", "-q:a", "5", ogg_path],
        check=True,
    )
    os.remove(wav_path)
    return peak_db, rms_db


def synth_pulse_blast(rng: random.Random) -> list[float]:
    """Sub-5ms punch, 140->32 Hz sub drop, metallic crackle tail — a shockwave, not a beep."""
    dur = 1.15
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    phase = 0.0
    lp = 0.0
    bp_prev = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        # Sub-5ms sharp air-crack transient
        crack = 0.0
        if t < 0.0045:
            env = math.sin((t / 0.0045) * math.pi)
            crack = (rng.uniform(-1.0, 1.0) * 0.7 + math.sin(2 * math.pi * 1600 * t) * 0.6) * env * 1.4

        # Heavy 140 -> 32 Hz sub-bass shockwave sweep
        freq = 32.0 + 108.0 * math.exp(-t * 6.8)
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        sub_env = min(1.0, t / 0.004) * math.exp(-t * 3.1)
        sub = soft_clip(math.sin(phase) + 0.35 * math.sin(phase * 2.0), 2.2) * sub_env

        # Metallic/crystalline resonant crackle tail
        noise = rng.uniform(-1.0, 1.0)
        lp = lp * 0.86 + noise * 0.14
        hp = noise - lp
        bp = hp - bp_prev * 0.5
        bp_prev = hp
        metal = (
            math.sin(2 * math.pi * 523.0 * t + 1.8 * math.sin(2 * math.pi * 190.0 * t)) * 0.25
            + math.sin(2 * math.pi * 831.0 * t) * 0.15
        ) * math.exp(-t * 5.2)
        crackle_env = math.exp(-max(0.0, t - 0.03) * 4.2) * (0.4 + 0.6 * abs(math.sin(2 * math.pi * 24.0 * t)))
        tail = (bp * 0.45 + metal * 0.55) * crackle_env * (1.0 if t > 0.003 else 0.0)

        # Smooth fade out at end
        fade_end = min(1.0, (dur - t) / 0.08)
        out[i] = (crack + sub * 1.05 + tail * 0.55) * fade_end
    return normalize_peak(out, -1.2)


def synth_ocean_ambient(rng: random.Random) -> list[float]:
    """14s seamless loop of filtered pink/brown surf, ~-14 dBFS RMS."""
    dur = 14.0
    n = int(SAMPLE_RATE * dur)
    raw = [0.0] * n

    # Pink + brown noise blend
    b0 = b1 = b2 = brown = 0.0
    for i in range(n):
        w = rng.uniform(-1.0, 1.0)
        b0 = 0.99765 * b0 + w * 0.0990460
        b1 = 0.96300 * b1 + w * 0.2965164
        b2 = 0.57000 * b2 + w * 1.0526913
        pink = (b0 + b1 + b2 + w * 0.1848) * 0.16
        brown = brown * 0.993 + w * 0.055

        t = i / SAMPLE_RATE
        # Integer cycles over 14s so swell envelopes loop seamlessly
        swell1 = 0.5 + 0.5 * math.sin(2 * math.pi * (2.0 / dur) * t)
        swell2 = 0.5 + 0.5 * math.sin(2 * math.pi * (3.0 / dur) * t + 1.4)
        surf_mod = 0.42 + 0.40 * (swell1 ** 1.6) + 0.22 * (swell2 ** 1.4)
        wash = pink * surf_mod * 0.72 + brown * (0.65 + 0.35 * swell1) * 0.85
        raw[i] = wash

    # Seamless crossfade overlap at loop seam (1.2s)
    xf = int(SAMPLE_RATE * 1.2)
    out = raw[:]
    for i in range(xf):
        a = i / xf
        # Blend tail into start
        idx_tail = n - xf + i
        out[i] = raw[i] * a + raw[idx_tail] * (1.0 - a)
    out = out[: n - xf]

    # One-pole gentle low-pass so there is zero harsh hiss
    lp = 0.0
    for i in range(len(out)):
        lp = lp * 0.78 + out[i] * 0.22
        out[i] = lp

    return normalize_rms(out, target_rms_db=-14.0, max_peak_db=-3.0)


def synth_bronze_bell(strikes: list[float], dur: float) -> list[float]:
    """Deep inharmonic bronze bell partials (hum, prime, minor 3rd, fifth, nominal, superquint)."""
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    base = 146.83  # D3 bronze bell fundamental
    partials = [
        (0.50, 0.70, 0.65),
        (1.00, 1.00, 1.05),
        (1.188, 0.65, 1.45),
        (1.506, 0.45, 1.95),
        (2.002, 0.55, 2.50),
        (2.756, 0.30, 3.80),
        (3.412, 0.18, 5.20),
    ]
    for onset in strikes:
        start_i = int(onset * SAMPLE_RATE)
        for i in range(start_i, n):
            t = (i - start_i) / SAMPLE_RATE
            atk = min(1.0, t / 0.008)
            clapper = math.sin(2 * math.pi * 680.0 * t) * math.exp(-t * 95.0) * 0.4
            s = clapper
            for ratio, amp, decay in partials:
                wobble = 1.0 + 0.0018 * math.sin(2 * math.pi * 2.4 * t)
                s += math.sin(2 * math.pi * (base * ratio * wobble) * t) * amp * math.exp(-t * decay)
            fade = min(1.0, (dur - (i / SAMPLE_RATE)) / 0.15)
            out[i] += s * atk * fade
    return normalize_peak(out, -1.5)


def synth_lantern_toggle(rng: random.Random) -> list[float]:
    """Crisp brass latch click + soft quartz hum."""
    dur = 0.34
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        # Brass latch click (two tight metallic transients)
        c1 = (math.sin(2 * math.pi * 2400 * t) + 0.5 * rng.uniform(-1, 1)) * math.exp(-t * 180.0)
        c2 = 0.0
        if t > 0.032:
            dt = t - 0.032
            c2 = (math.sin(2 * math.pi * 3100 * dt) + 0.4 * rng.uniform(-1, 1)) * math.exp(-dt * 210.0) * 0.85
        # Soft warm quartz hum
        hum_env = min(1.0, max(0.0, (t - 0.025) / 0.04)) * math.exp(-max(0.0, t - 0.04) * 7.5)
        hum = (math.sin(2 * math.pi * 330.0 * t) * 0.5 + math.sin(2 * math.pi * 660.0 * t) * 0.25) * hum_env
        out[i] = c1 * 0.8 + c2 * 0.7 + hum * 0.45
    return normalize_peak(out, -2.5)


def synth_grapple_fire(rng: random.Random) -> list[float]:
    """Spring release, taut cable zip, and metallic anchor clink."""
    dur = 0.58
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        # Spring launch
        spring = math.sin(2 * math.pi * (280 + 420 * math.exp(-t * 25)) * t) * math.exp(-t * 22.0) * 0.7
        # Rising cable zip
        zip_f = 900.0 + 1800.0 * min(1.0, t / 0.32)
        phase += 2 * math.pi * zip_f / SAMPLE_RATE
        zip_env = min(1.0, t / 0.02) * math.exp(-max(0.0, t - 0.08) * 6.0)
        cable = (math.sin(phase) * 0.35 + rng.uniform(-1, 1) * 0.25) * zip_env
        # Metallic anchor clink at 0.28s
        clink = 0.0
        if t >= 0.28:
            dt = t - 0.28
            clink = (
                math.sin(2 * math.pi * 1760 * dt) * 0.6
                + math.sin(2 * math.pi * 2790 * dt) * 0.45
                + math.sin(2 * math.pi * 4120 * dt) * 0.25
            ) * math.exp(-dt * 24.0) * 1.15
        out[i] = spring + cable * 0.65 + clink
    return normalize_peak(out, -1.8)


def synth_relic_pickup() -> list[float]:
    """Crisp crystalline rising chime."""
    dur = 0.55
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    notes = [(0.0, 587.33), (0.075, 880.0), (0.15, 1174.66)]
    for onset, freq in notes:
        si = int(onset * SAMPLE_RATE)
        for i in range(si, n):
            t = (i - si) / SAMPLE_RATE
            env = min(1.0, t / 0.006) * math.exp(-t * 7.5)
            out[i] += (math.sin(2 * math.pi * freq * t) + 0.35 * math.sin(2 * math.pi * freq * 2.003 * t)) * env
    return normalize_peak(out, -2.0)


def synth_relic_drop(rng: random.Random) -> list[float]:
    """Heavy wet stone/crystal thud."""
    dur = 0.36
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    phase = 0.0
    lp = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 58.0 + 95.0 * math.exp(-t * 24.0)
        phase += 2 * math.pi * freq / SAMPLE_RATE
        thud = soft_clip(math.sin(phase), 1.8) * math.exp(-t * 14.0)
        lp = lp * 0.72 + rng.uniform(-1, 1) * 0.28
        grit = lp * math.exp(-t * 32.0) * 0.55
        clack = math.sin(2 * math.pi * 420.0 * t) * math.exp(-t * 48.0) * 0.25
        out[i] = thud + grit + clack
    return normalize_peak(out, -2.0)


def synth_relic_deliver() -> list[float]:
    """Rich harmonic major-9th extraction chord shimmer."""
    dur = 1.45
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    chord = [(0.0, 293.66), (0.06, 440.0), (0.12, 554.37), (0.18, 659.25), (0.26, 880.0)]
    for onset, freq in chord:
        si = int(onset * SAMPLE_RATE)
        for i in range(si, n):
            t = (i - si) / SAMPLE_RATE
            env = min(1.0, t / 0.015) * math.exp(-t * 2.4)
            shimmer = 1.0 + 0.08 * math.sin(2 * math.pi * 5.5 * t)
            out[i] += (math.sin(2 * math.pi * freq * t) + 0.3 * math.sin(2 * math.pi * freq * 2.0 * t)) * env * shimmer
    return normalize_peak(out, -1.6)


def synth_beacon_ignite() -> list[float]:
    """Rising crystal lighthouse resonance swell."""
    dur = 1.35
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    p1 = p2 = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        f1 = 220.0 + 440.0 * (1.0 - math.exp(-t * 2.6))
        f2 = f1 * 1.498
        p1 += 2 * math.pi * f1 / SAMPLE_RATE
        p2 += 2 * math.pi * f2 / SAMPLE_RATE
        env = min(1.0, t / 0.25) * math.exp(-max(0.0, t - 0.38) * 2.6)
        fade = min(1.0, (dur - t) / 0.12)
        out[i] = (math.sin(p1) * 0.65 + math.sin(p2) * 0.45 + math.sin(p1 * 2.0) * 0.2) * env * fade
    return normalize_peak(out, -1.8)


def synth_sentinel_alert(rng: random.Random) -> list[float]:
    """Eerie coral-gear metallic screech warning."""
    dur = 0.78
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    p = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        base_f = 420.0 + 360.0 * math.sin(min(1.0, t / 0.45) * math.pi)
        mod = 120.0 * math.sin(2 * math.pi * 38.0 * t)
        p += 2 * math.pi * (base_f + mod) / SAMPLE_RATE
        env = min(1.0, t / 0.03) * math.exp(-max(0.0, t - 0.18) * 4.0)
        grit = rng.uniform(-1, 1) * 0.18 * env
        out[i] = (soft_clip(math.sin(p) + 0.5 * math.sin(p * 1.414), 2.0) * env + grit)
    return normalize_peak(out, -1.8)


def synth_sentinel_stun() -> list[float]:
    """Crystalline downward power-down."""
    dur = 0.85
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    p = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 820.0 * math.exp(-t * 2.8) + 95.0
        p += 2 * math.pi * freq / SAMPLE_RATE
        env = min(1.0, t / 0.015) * math.exp(-t * 2.9)
        chime = math.sin(2 * math.pi * 1240.0 * t) * math.exp(-t * 9.0) * 0.35
        out[i] = (math.sin(p) * 0.75 + math.sin(p * 1.5) * 0.3) * env + chime
    return normalize_peak(out, -2.0)


def synth_ui_click() -> list[float]:
    """Subtle crisp brass click."""
    dur = 0.085
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        env = min(1.0, t / 0.002) * math.exp(-t * 68.0)
        out[i] = (math.sin(2 * math.pi * 1480 * t) * 0.7 + math.sin(2 * math.pi * 2650 * t) * 0.4) * env
    return normalize_peak(out, -4.5)


def synth_upgrade_buy() -> list[float]:
    """Satisfying brass anvil strike + bright harmonic confirmation."""
    dur = 0.72
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        anvil = (
            math.sin(2 * math.pi * 784.0 * t) * 0.55
            + math.sin(2 * math.pi * 1568.0 * t) * 0.4
            + math.sin(2 * math.pi * 2480.0 * t) * 0.25
        ) * math.exp(-t * 11.0)
        confirm = 0.0
        if t > 0.10:
            dt = t - 0.10
            confirm = (math.sin(2 * math.pi * 1046.5 * dt) + 0.4 * math.sin(2 * math.pi * 1568.0 * dt)) * math.exp(-dt * 5.5) * 0.8
        out[i] = anvil + confirm
    return normalize_peak(out, -1.8)


def main() -> None:
    rng = random.Random(42)

    bell1 = synth_bronze_bell([0.0], 3.2)
    bell3 = synth_bronze_bell([0.0, 0.52, 1.04], 3.8)
    deliver = synth_relic_deliver()
    alert = synth_sentinel_alert(rng)

    clips = {
        "pulse_blast": synth_pulse_blast(rng),
        "ocean_ambient": synth_ocean_ambient(rng),
        "bell_1st": bell1,
        "bell_strike": bell1,
        "bell_3rd": bell3,
        "lantern_toggle": synth_lantern_toggle(rng),
        "grapple_fire": synth_grapple_fire(rng),
        "relic_pickup": synth_relic_pickup(),
        "relic_drop": synth_relic_drop(rng),
        "relic_deliver": deliver,
        "relic_extract": deliver,
        "beacon_ignite": synth_beacon_ignite(),
        "sentinel_alert": alert,
        "sentinel_hit": alert,
        "sentinel_stun": synth_sentinel_stun(),
        "ui_click": synth_ui_click(),
        "upgrade_buy": synth_upgrade_buy(),
    }

    print(f"Generating {len(clips)} deterministic DSP audio assets (seed=42, peak <= -1.0 dBFS)...")
    for name, samples in clips.items():
        peak_db, rms_db = write_wav_and_ogg(name, samples)
        print(f"  {name:<16} -> {name}.ogg | peak={peak_db:6.2f} dBFS | rms={rms_db:6.2f} dBFS | dur={len(samples)/SAMPLE_RATE:.2f}s")
    print("ALL AUDIO ASSETS VERIFIED CLEAN (0 clipping, peak <= -1.0 dBFS).")


if __name__ == "__main__":
    main()
