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


def _biquad_bandpass(samples: list[float], center_hz: float, q: float) -> list[float]:
    """Deterministic zero-dep RBJ biquad bandpass filter for glass friction/clink transients."""
    w0 = 2.0 * math.pi * center_hz / SAMPLE_RATE
    alpha = math.sin(w0) / (2.0 * q)
    b0 = alpha
    b1 = 0.0
    b2 = -alpha
    a0 = 1.0 + alpha
    a1 = -2.0 * math.cos(w0)
    a2 = 1.0 - alpha
    b0 /= a0; b1 /= a0; b2 /= a0; a1 /= a0; a2 /= a0
    x1 = x2 = y1 = y2 = 0.0
    out = [0.0] * len(samples)
    for i, x0 in enumerate(samples):
        y0 = b0 * x0 + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1 = x1, x0
        y2, y1 = y1, y0
        out[i] = y0
    return out


def synth_relic_pickup(rng: random.Random) -> list[float]:
    """Tactile glass-handling pickup: 3 micro-transients (0/28/62ms), high-Q inharmonic glass
    partials (2450/3780/5120/6840 Hz), fast glassy decay (120-260ms), and 15ms 3-7 kHz scrape."""
    dur = 0.42
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n

    # 3 micro-transients simulating fingers gripping and lifting clinking glass facets
    clinks = [
        (0.000, 1.00, 1.00, 0.22),
        (0.028, 0.72, 1.045, 0.17),
        (0.062, 0.88, 0.982, 0.26),
    ]
    # High-Q inharmonic glass resonance partials with slight doublet detuning
    partials = [
        (2450.0, 0.95, 16.0),
        (2461.0, 0.35, 14.5),
        (3780.0, 0.78, 22.0),
        (5120.0, 0.56, 28.0),
        (6840.0, 0.34, 35.0),
    ]

    for onset, amp, pitch_mult, decay_len in clinks:
        si = int(onset * SAMPLE_RATE)
        # Tight impulse click right at glass contact
        imp_noise = [rng.uniform(-1.0, 1.0) * math.exp(-k / (SAMPLE_RATE * 0.0018)) for k in range(int(SAMPLE_RATE * 0.012))]
        imp_bp = _biquad_bandpass(imp_noise, 4800.0 * pitch_mult, 2.2)
        for k, v in enumerate(imp_bp):
            if si + k < n:
                out[si + k] += v * amp * 1.65

        for i in range(si, n):
            t = (i - si) / SAMPLE_RATE
            if t > decay_len * 1.35:
                break
            atk = min(1.0, t / 0.0012)
            s = 0.0
            for freq, p_amp, p_decay in partials:
                s += math.sin(2.0 * math.pi * (freq * pitch_mult) * t) * p_amp * math.exp(-t * p_decay)
            out[i] += s * atk * amp * 0.42

    # Tiny crisp band-passed friction scrape (3-7 kHz, ~15ms) right as fingers grip & lift
    scrape_len = int(SAMPLE_RATE * 0.032)
    scrape_raw = [0.0] * scrape_len
    for k in range(scrape_len):
        t = k / SAMPLE_RATE
        env = math.sin(min(1.0, t / 0.016) * math.pi) if t < 0.016 else 0.0
        scrape_raw[k] = rng.uniform(-1.0, 1.0) * env
    scrape_bp = _biquad_bandpass(scrape_raw, 4900.0, 1.3)
    scrape_start = int(0.006 * SAMPLE_RATE)
    for k, v in enumerate(scrape_bp):
        if scrape_start + k < n:
            out[scrape_start + k] += v * 1.2

    # Smooth tail fade
    for i in range(int(0.04 * SAMPLE_RATE)):
        idx = n - 1 - i
        out[idx] *= i / (0.04 * SAMPLE_RATE)
    return normalize_peak(out, -1.6)


def synth_relic_drop(rng: random.Random) -> list[float]:
    """Heavier double glass-on-stone clink + subtle crystal ring + dampened stone thud."""
    dur = 0.48
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    phase = 0.0

    # Dampened wet-stone contact thud
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 56.0 + 92.0 * math.exp(-t * 26.0)
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        out[i] += soft_clip(math.sin(phase), 1.9) * math.exp(-t * 16.0) * 0.72

    # Double rebounding glass-on-stone clink (0ms primary + 46ms bounce)
    bounces = [(0.000, 1.00, 1.00), (0.046, 0.56, 1.06)]
    glass_partials = [
        (1980.0, 0.80, 18.0),
        (3140.0, 0.65, 24.0),
        (4620.0, 0.48, 32.0),
        (6180.0, 0.30, 42.0),
    ]
    for onset, amp, mult in bounces:
        si = int(onset * SAMPLE_RATE)
        noise = [rng.uniform(-1.0, 1.0) * math.exp(-k / (SAMPLE_RATE * 0.0025)) for k in range(int(SAMPLE_RATE * 0.015))]
        clink_bp = _biquad_bandpass(noise, 3900.0 * mult, 1.8)
        for k, v in enumerate(clink_bp):
            if si + k < n:
                out[si + k] += v * amp * 1.4
        for i in range(si, n):
            t = (i - si) / SAMPLE_RATE
            atk = min(1.0, t / 0.0014)
            s = 0.0
            for freq, p_amp, p_decay in glass_partials:
                s += math.sin(2.0 * math.pi * (freq * mult) * t) * p_amp * math.exp(-t * p_decay)
            out[i] += s * atk * amp * 0.45

    return normalize_peak(out, -1.6)


def synth_relic_deliver(rng: random.Random) -> list[float]:
    """Crisp cascading glass-chime arpeggio + warm brass lock click."""
    dur = 1.38
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    # Cascading crystal-glass arpeggio with subtle inharmonic sparkle
    notes = [
        (0.00, 1046.50, 0.72),
        (0.065, 1318.51, 0.78),
        (0.130, 1567.98, 0.85),
        (0.195, 2093.00, 0.92),
        (0.265, 2637.02, 0.80),
        (0.340, 3520.00, 0.60),
    ]
    for onset, freq, amp in notes:
        si = int(onset * SAMPLE_RATE)
        for i in range(si, n):
            t = (i - si) / SAMPLE_RATE
            atk = min(1.0, t / 0.0035)
            s = (
                math.sin(2.0 * math.pi * freq * t) * math.exp(-t * 4.2)
                + math.sin(2.0 * math.pi * (freq * 2.012) * t) * 0.32 * math.exp(-t * 8.5)
                + math.sin(2.0 * math.pi * (freq * 2.756) * t) * 0.14 * math.exp(-t * 14.0)
            )
            out[i] += s * atk * amp * 0.45

    # Warm brass lock click at 0.39s confirming dock vault seal
    lock_i = int(0.39 * SAMPLE_RATE)
    for k in range(int(0.045 * SAMPLE_RATE)):
        if lock_i + k >= n:
            break
        t = k / SAMPLE_RATE
        latch = (
            math.sin(2.0 * math.pi * 620.0 * t) * 0.55
            + math.sin(2.0 * math.pi * 1840.0 * t) * 0.42
            + rng.uniform(-1.0, 1.0) * 0.25
        ) * math.exp(-t * 120.0)
        out[lock_i + k] += latch * 0.9

    return normalize_peak(out, -1.5)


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


def synth_tide_alarm() -> list[float]:
    """Haunting flood / dam-breach civil-defense siren loop (7.0s seamless = two 3.5s wails).
    Fundamental sweeps smoothly 340 Hz -> 690 Hz -> 340 Hz with brassy horn harmonics
    and wrapped atmospheric reverb tail, mixed cleanly around -8 dBFS RMS (peak <= -1.2 dBFS)."""
    dur = 7.0
    wail_dur = 3.5
    n = int(SAMPLE_RATE * dur)
    dry = [0.0] * n
    phase = 0.0
    sub_phase = 0.0

    for i in range(n):
        t = i / SAMPLE_RATE
        u = (t % wail_dur) / wail_dur  # 0..1 per 3.5s wail
        # Smooth civil-defense siren turbine swell: rises firmly to peak then wails down
        swell = 0.5 - 0.5 * math.cos(2.0 * math.pi * u)
        # Slight asymmetric turbine curve (spends dramatic weight near the crest)
        shaped = swell ** 0.85
        freq = 340.0 + 350.0 * shaped  # 340 Hz -> 690 Hz -> 340 Hz
        # Subtle coastal wind vibrato (~2.8 Hz)
        vib = 1.0 + 0.0035 * math.sin(2.0 * math.pi * 2.8 * t)
        f_inst = freq * vib

        phase += 2.0 * math.pi * f_inst / SAMPLE_RATE
        sub_phase += 2.0 * math.pi * (f_inst * 0.5) / SAMPLE_RATE

        # Amplitude breathes organically with the siren rotor speed (louder at peak pitch)
        amp = 0.58 + 0.42 * shaped
        horn = (
            math.sin(phase) * 0.68
            + math.sin(phase * 2.0) * 0.34
            + math.sin(phase * 3.0) * 0.20
            + math.sin(phase * 4.0) * 0.09
            + math.sin(sub_phase) * 0.16
        )
        dry[i] = soft_clip(horn, 1.65) * amp

    # Seamless circular multi-tap atmospheric coastal reverb (wraps cleanly modulo n)
    taps = [
        (int(0.083 * SAMPLE_RATE), 0.28),
        (int(0.171 * SAMPLE_RATE), 0.21),
        (int(0.289 * SAMPLE_RATE), 0.15),
        (int(0.431 * SAMPLE_RATE), 0.11),
        (int(0.619 * SAMPLE_RATE), 0.07),
    ]
    out = [0.0] * n
    for i in range(n):
        acc = dry[i] * 0.78
        for delay, gain in taps:
            acc += dry[(i - delay) % n] * gain
        out[i] = acc

    # Warm coastal lowpass (~2600 Hz) so the siren is ominous without harsh ear fatigue
    rc = 1.0 / (2.0 * math.pi * 2600.0)
    dt = 1.0 / SAMPLE_RATE
    alpha = dt / (rc + dt)
    # Warm up filter state from tail so the loop seam is click-free
    lp = out[-1]
    for _ in range(2):
        for i in range(n):
            lp += alpha * (out[i] - lp)
            out[i] = lp

    return normalize_rms(out, target_rms_db=-8.5, max_peak_db=-1.5)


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


def synth_pickaxe_hit(rng: random.Random) -> list[float]:
    """Crisp iron pickaxe strike on solid crystal: sharp metallic ping + glassy crack burst."""
    dur = 0.46
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    # Sharp iron-on-rock impact transient
    raw_imp = [rng.uniform(-1.0, 1.0) * math.exp(-k / (SAMPLE_RATE * 0.008)) for k in range(int(SAMPLE_RATE * 0.05))]
    bp_rock = _biquad_bandpass(raw_imp, 2900.0, 1.8)
    for k, v in enumerate(bp_rock):
        out[k] += v * 1.45
    # Metallic pick ringing + glassy crystal shatter overtones
    partials = [
        (920.0, 0.55, 22.0),
        (1640.0, 0.72, 18.0),
        (2890.0, 0.85, 16.0),
        (4310.0, 0.65, 24.0),
        (6120.0, 0.42, 32.0),
    ]
    for i in range(n):
        t = i / SAMPLE_RATE
        atk = min(1.0, t / 0.0015)
        thud = math.sin(2.0 * math.pi * (110.0 + 160.0 * math.exp(-t * 45.0)) * t) * math.exp(-t * 28.0) * 0.65
        ring = 0.0
        for f, a, d in partials:
            ring += math.sin(2.0 * math.pi * f * t) * a * math.exp(-t * d)
        out[i] += (thud + ring * 0.42) * atk
    return normalize_peak(out, -1.6)


def synth_smelter_lava(rng: random.Random) -> list[float]:
    """Low roaring foundry furnace fire + bubbling molten glass-lava hiss (3.8s)."""
    dur = 3.80
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    brown = 0.0
    lp = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        w = rng.uniform(-1.0, 1.0)
        brown = brown * 0.990 + w * 0.075
        lp = lp * 0.88 + w * 0.12
        hp = w - lp
        env = min(1.0, t / 0.30) * min(1.0, (dur - t) / 0.45)
        # Roaring sub-furnace rumble
        roar = (brown * 1.6 + math.sin(2.0 * math.pi * 62.0 * t) * 0.18) * (0.75 + 0.25 * math.sin(2.0 * math.pi * 1.4 * t))
        # Molten sizzling hiss
        sizzle = hp * (0.28 + 0.18 * math.sin(2.0 * math.pi * 3.7 * t))
        out[i] = soft_clip(roar + sizzle, 1.6) * env
    # Periodic molten lava bubble pops
    for onset in (0.45, 1.05, 1.52, 2.18, 2.74, 3.18):
        si = int(onset * SAMPLE_RATE)
        pop_len = int(0.085 * SAMPLE_RATE)
        p = 0.0
        for k in range(pop_len):
            if si + k >= n:
                break
            lt = k / SAMPLE_RATE
            f = 180.0 + 340.0 * (lt / 0.085)
            p += 2.0 * math.pi * f / SAMPLE_RATE
            out[si + k] += math.sin(p) * math.sin((lt / 0.085) * math.pi) * 0.42
    return normalize_peak(out, -1.6)


def synth_mold_cool(rng: random.Random) -> list[float]:
    """Sharp molten steam-quench hiss transitioning into a pure crystalline key chime (2.4s)."""
    dur = 2.40
    n = int(SAMPLE_RATE * dur)
    raw_steam = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        env = min(1.0, t / 0.03) * math.exp(-t * 2.2)
        raw_steam[i] = rng.uniform(-1.0, 1.0) * env
    steam = _biquad_bandpass(raw_steam, 4200.0, 0.9)
    out = [s * 1.35 for s in steam]
    # Crystalline key forge chime blooming as the steam clears
    notes = [(0.55, 1174.66, 0.65), (0.72, 1567.98, 0.78), (0.90, 2349.32, 0.85)]
    for onset, freq, amp in notes:
        si = int(onset * SAMPLE_RATE)
        for i in range(si, n):
            lt = (i - si) / SAMPLE_RATE
            atk = min(1.0, lt / 0.008)
            s = (
                math.sin(2.0 * math.pi * freq * lt) * math.exp(-lt * 2.4)
                + math.sin(2.0 * math.pi * (freq * 2.008) * lt) * 0.30 * math.exp(-lt * 5.2)
            )
            out[i] += s * atk * amp * 0.45
    return normalize_peak(out, -1.5)


def synth_gate_open(rng: random.Random) -> list[float]:
    """Massive grinding basalt cavern gate sliding open + ominous horror bass drop (2.8s)."""
    dur = 2.80
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    brown = 0.0
    sub_p = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        w = rng.uniform(-1.0, 1.0)
        brown = brown * 0.985 + w * 0.09
        grind_env = min(1.0, t / 0.14) * min(1.0, (2.25 - t) / 0.45) if t < 2.25 else 0.0
        # Heavy scraping stone harmonics
        scrape = (
            brown * 1.4
            + math.sin(2.0 * math.pi * 88.0 * t + 2.4 * math.sin(2.0 * math.pi * 17.0 * t)) * 0.45
            + math.sin(2.0 * math.pi * 142.0 * t) * 0.25
        ) * grind_env
        # Ominous sub-bass horror drop as the 3 Stalkers awaken!
        drop = 0.0
        if t >= 0.40:
            lt = t - 0.40
            f = 34.0 + 78.0 * math.exp(-lt * 2.4)
            sub_p += 2.0 * math.pi * f / SAMPLE_RATE
            drop = soft_clip(math.sin(sub_p) + 0.35 * math.sin(sub_p * 1.5), 2.1) * min(1.0, lt / 0.06) * math.exp(-lt * 1.25)
        fade = min(1.0, (dur - t) / 0.15)
        out[i] = soft_clip(scrape * 0.72 + drop * 0.95, 1.8) * fade
    return normalize_peak(out, -1.4)


def synth_stalker_hiss(rng: random.Random) -> list[float]:
    """Eerie breathy shadow recoil hiss when a Shadow Stalker is frozen by [F] light (0.95s)."""
    dur = 0.95
    n = int(SAMPLE_RATE * dur)
    raw = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        env = min(1.0, t / 0.025) * math.exp(-t * 3.8)
        raw[i] = rng.uniform(-1.0, 1.0) * env
    hiss_hi = _biquad_bandpass(raw, 3400.0, 1.6)
    hiss_mid = _biquad_bandpass(raw, 1150.0, 2.2)
    out = [0.0] * n
    p = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        f = 580.0 * math.exp(-t * 2.6) + 190.0
        p += 2.0 * math.pi * f / SAMPLE_RATE
        screech = math.sin(p + 1.8 * math.sin(2.0 * math.pi * 44.0 * t)) * math.exp(-t * 4.5) * 0.30
        out[i] = soft_clip(hiss_hi[i] * 1.25 + hiss_mid[i] * 0.95 + screech, 1.7)
    return normalize_peak(out, -1.8)


def synth_stage2_chase(rng: random.Random) -> list[float]:
    """Relentless pulsing dark horror chase heartbeat + sub drone loop (4.0s seamless)."""
    dur = 4.0
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    # 8 double-heartbeats over 4.0s (120 BPM urgent panic pulse) + pulsing ominous sub-saw drone
    beat_period = 0.50
    for i in range(n):
        t = i / SAMPLE_RATE
        bt = t % beat_period
        # Lub-dub visceral sub heartbeat
        lub = math.sin(2.0 * math.pi * (46.0 + 48.0 * math.exp(-bt * 30.0)) * bt) * math.exp(-bt * 16.0)
        dub = 0.0
        if bt >= 0.14:
            dt2 = bt - 0.14
            dub = math.sin(2.0 * math.pi * (42.0 + 38.0 * math.exp(-dt2 * 32.0)) * dt2) * math.exp(-dt2 * 18.0) * 0.72
        # Integer-cycle ominous dissonant chase drone (seamless at 4.0s)
        pulse_mod = 0.55 + 0.45 * math.sin(2.0 * math.pi * (2.0 / dur) * t)
        drone = (
            math.sin(2.0 * math.pi * 55.0 * t) * 0.45
            + math.sin(2.0 * math.pi * 58.25 * t) * 0.32
            + math.sin(2.0 * math.pi * 110.0 * t) * 0.22
            + math.sin(2.0 * math.pi * 164.0 * t) * 0.14
        ) * pulse_mod
        # Subtle breathless tension hiss
        grit = rng.uniform(-1.0, 1.0) * 0.05 * pulse_mod
        out[i] = soft_clip((lub + dub) * 0.85 + drone * 0.58 + grit, 1.7)
    # Gentle lowpass so chase loop is deep, tense, and never fatiguing
    rc = 1.0 / (2.0 * math.pi * 1600.0)
    dt = 1.0 / SAMPLE_RATE
    alpha = dt / (rc + dt)
    lp = out[-1]
    for _ in range(2):
        for i in range(n):
            lp += alpha * (out[i] - lp)
            out[i] = lp
    return normalize_rms(out, target_rms_db=-10.0, max_peak_db=-1.5)


def synth_stage2_escape() -> list[float]:
    """Warm radiant harmonic swell upon stepping into the White Exit Light (2.6s)."""
    dur = 2.60
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    chord = [
        (261.63, 0.55),  # C4
        (329.63, 0.48),  # E4
        (392.00, 0.52),  # G4
        (523.25, 0.62),  # C5
        (659.25, 0.45),  # E5
        (783.99, 0.36),  # G5
        (1046.50, 0.28), # C6
    ]
    for i in range(n):
        t = i / SAMPLE_RATE
        atk = min(1.0, t / 0.35) ** 1.4
        rel = min(1.0, (dur - t) / 0.85)
        shimmer = 1.0 + 0.06 * math.sin(2.0 * math.pi * 4.5 * t)
        s = 0.0
        for freq, amp in chord:
            s += math.sin(2.0 * math.pi * freq * t) * amp
        out[i] = soft_clip(s * 0.35 * shimmer, 1.3) * atk * rel
    return normalize_peak(out, -1.5)


def synth_cavern_ambient(rng: random.Random) -> list[float]:
    """18s seamless horror obsidian cavern ambience: eerie hollow cave wind + distinct
    echoing water droplets ('plip... plip...') + cracking basalt stone fissures +
    falling pebbles + lush cavern echo/reverb (deterministic seed=42, peak <= -1.2 dBFS)."""
    dur = 18.0
    n = int(SAMPLE_RATE * dur)
    bed = [0.0] * n

    # Eerie hollow subterranean cave wind / resonant draft bed
    brown = 0.0
    b0 = b1 = 0.0
    wind_bp_lp = 0.0
    wind_bp_hp = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        w = rng.uniform(-1.0, 1.0)
        brown = brown * 0.994 + w * 0.048
        b0 = 0.995 * b0 + w * 0.065
        b1 = 0.955 * b1 + w * 0.145
        draft = 0.50 + 0.50 * math.sin(2.0 * math.pi * (2.0 / dur) * t + 0.6)
        gust = 0.50 + 0.50 * math.sin(2.0 * math.pi * (3.0 / dur) * t + 2.1)
        # Whistle-like hollow tunnel wind band
        wind_bp_lp = wind_bp_lp * 0.94 + w * 0.06
        wind_bp_hp = wind_bp_hp * 0.992 + wind_bp_lp * 0.008
        hollow_wind = (wind_bp_lp - wind_bp_hp) * (0.65 + 1.85 * (gust ** 2.0))
        # Subtle eerie cave modal resonance (~48 Hz & ~73 Hz)
        cav_res = math.sin(2.0 * math.pi * 48.0 * t) * 0.075 + math.sin(2.0 * math.pi * 73.0 * t) * 0.035
        bed[i] = (brown * 0.72 + (b0 + b1) * 0.10 * draft + hollow_wind * 1.15 + cav_res * draft) * 0.55

    events = [0.0] * n

    # 1. Distinct echoing water droplets ('plip... plip...')
    droplets = [
        (0.85, 860.0, 0.78),
        (3.15, 1120.0, 0.66),
        (4.20, 790.0, 0.58),
        (6.75, 980.0, 0.82),
        (9.60, 1260.0, 0.62),
        (10.85, 840.0, 0.74),
        (13.30, 1060.0, 0.68),
        (16.95, 920.0, 0.80),
    ]
    for onset, base_f, amp in droplets:
        si = int(onset * SAMPLE_RATE)
        dlen = int(0.11 * SAMPLE_RATE)
        ph = 0.0
        for k in range(dlen):
            lt = k / SAMPLE_RATE
            # Classic bubble-pitch chirp upward
            f = base_f * (1.0 + 1.25 * (lt / 0.055 if lt < 0.055 else 1.0))
            ph += 2.0 * math.pi * f / SAMPLE_RATE
            env = min(1.0, lt / 0.0025) * math.exp(-lt * 46.0)
            events[(si + k) % n] += math.sin(ph) * env * amp * 0.72

    # 2. Deep shifting stone tectonic groans (3 slow ominous creaks)
    for onset, g_dur, f0, f1 in [
        (2.3, 2.4, 68.0, 44.0),
        (8.6, 2.7, 60.0, 39.0),
        (14.0, 2.1, 74.0, 48.0),
    ]:
        si = int(onset * SAMPLE_RATE)
        gn = int(g_dur * SAMPLE_RATE)
        p = 0.0
        for k in range(gn):
            idx = (si + k) % n
            lt = k / SAMPLE_RATE
            u = lt / g_dur
            env = math.sin(u * math.pi) ** 1.5
            f = f0 + (f1 - f0) * u + 8.0 * math.sin(2.0 * math.pi * 6.2 * lt)
            p += 2.0 * math.pi * f / SAMPLE_RATE
            grit = rng.uniform(-1.0, 1.0) * 0.16
            events[idx] += soft_clip(math.sin(p) * 0.55 + math.sin(p * 1.92) * 0.28 + grit, 1.8) * env * 0.34

    # 3. Sharp cracking basalt stone fissures (5 crisp snap-cracks)
    for onset, amp, pitch in [
        (1.45, 0.80, 1.00),
        (5.10, 0.68, 1.18),
        (7.75, 0.88, 0.88),
        (11.65, 0.75, 1.10),
        (15.55, 0.86, 0.94),
    ]:
        si = int(onset * SAMPLE_RATE)
        crack_n = int(0.14 * SAMPLE_RATE)
        raw = [rng.uniform(-1.0, 1.0) * math.exp(-k / (SAMPLE_RATE * 0.009)) for k in range(crack_n)]
        bp = _biquad_bandpass(raw, 2100.0 * pitch, 1.6)
        bp_lo = _biquad_bandpass(raw, 420.0 * pitch, 1.4)
        for k in range(crack_n):
            idx = (si + k) % n
            lt = k / SAMPLE_RATE
            thump = math.sin(2.0 * math.pi * (118.0 * pitch) * lt) * math.exp(-lt * 42.0) * 0.45
            events[idx] += (bp[k] * 1.4 + bp_lo[k] * 1.1 + thump) * amp

    # 4. Falling pebbles & echoing rock clatters
    pebble_clusters = [
        (1.68, [0.0, 0.07, 0.16, 0.29, 0.46]),
        (5.45, [0.0, 0.05, 0.13, 0.24, 0.39, 0.55]),
        (11.92, [0.0, 0.08, 0.18, 0.31, 0.48]),
        (15.85, [0.0, 0.06, 0.14, 0.27]),
    ]
    for base_t, offsets in pebble_clusters:
        for idx_p, off in enumerate(offsets):
            si = int((base_t + off) * SAMPLE_RATE)
            plen = int(0.035 * SAMPLE_RATE)
            p_hz = 1650.0 + ((idx_p * 530) % 1900)
            p_amp = 0.50 * (0.82 ** idx_p)
            raw = [rng.uniform(-1.0, 1.0) * math.exp(-k / (SAMPLE_RATE * 0.0035)) for k in range(plen)]
            clack = _biquad_bandpass(raw, p_hz, 3.2)
            for k in range(plen):
                events[(si + k) % n] += clack[k] * p_amp * 1.55

    # Lush multi-tap circular cavern echo/reverb (droplets, cracks & pebbles ring deeply)
    taps = [
        (int(0.118 * SAMPLE_RATE), 0.38),
        (int(0.271 * SAMPLE_RATE), 0.28),
        (int(0.467 * SAMPLE_RATE), 0.20),
        (int(0.733 * SAMPLE_RATE), 0.14),
        (int(1.061 * SAMPLE_RATE), 0.09),
    ]
    out = [0.0] * n
    for i in range(n):
        acc = bed[i] + events[i] * 0.78
        for delay, gain in taps:
            acc += events[(i - delay) % n] * gain
        out[i] = acc

    rc = 1.0 / (2.0 * math.pi * 4600.0)
    dt = 1.0 / SAMPLE_RATE
    alpha = dt / (rc + dt)
    lp = out[-1]
    for i in range(n):
        lp += alpha * (out[i] - lp)
        out[i] = lp

    return normalize_rms(out, target_rms_db=-15.5, max_peak_db=-1.5)


def synth_stalker_roar(rng: random.Random) -> list[float]:
    """Deep monstrous guttural Shadow Stalker horror roar with cavern echo tail (2.2s)."""
    dur = 2.20
    n = int(SAMPLE_RATE * dur)
    dry = [0.0] * n
    ph1 = ph2 = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        # Growling fundamental sweeping up then plunging into the abyss
        f = 92.0 + 48.0 * math.exp(-((t - 0.30) ** 2) / 0.09) - 34.0 * (t / dur)
        flutter = 1.0 + 0.14 * math.sin(2.0 * math.pi * 23.0 * t)
        ph1 += 2.0 * math.pi * max(28.0, f * flutter) / SAMPLE_RATE
        ph2 += 2.0 * math.pi * max(40.0, f * 1.498) / SAMPLE_RATE
        atk = min(1.0, t / 0.06) ** 0.7
        rel = math.exp(-max(0.0, t - 0.38) * 1.95)
        env = atk * rel
        growl = soft_clip(math.sin(ph1) * 0.8 + math.sin(ph1 * 2.0) * 0.45 + math.sin(ph2) * 0.35, 3.2)
        breath = rng.uniform(-1.0, 1.0) * (0.45 + 0.55 * abs(math.sin(2.0 * math.pi * 17.0 * t)))
        dry[i] = (growl * 0.78 + breath * 0.42) * env

    mid_bp = _biquad_bandpass(dry, 520.0, 1.3)
    hi_bp = _biquad_bandpass(dry, 1380.0, 1.6)
    shaped = [dry[i] * 0.65 + mid_bp[i] * 0.95 + hi_bp[i] * 0.45 for i in range(n)]

    # Deep cavern echo tail
    out = shaped[:]
    for delay_s, g in [(0.19, 0.34), (0.43, 0.22), (0.76, 0.13)]:
        d = int(delay_s * SAMPLE_RATE)
        for i in range(d, n):
            out[i] += shaped[i - d] * g
    for i in range(int(0.15 * SAMPLE_RATE)):
        out[n - 1 - i] *= i / (0.15 * SAMPLE_RATE)
    return normalize_peak(out, -1.2)


def synth_stalker_footsteps(rng: random.Random) -> list[float]:
    """Creepy heavy echoing stalking footsteps on wet basalt stone (4 steps, 1.85s)."""
    dur = 1.85
    n = int(SAMPLE_RATE * dur)
    dry = [0.0] * n
    steps = [(0.05, 1.00, 1.0), (0.48, 0.86, 1.12), (0.94, 0.96, 0.95), (1.38, 0.88, 1.08)]
    for onset, amp, pitch in steps:
        si = int(onset * SAMPLE_RATE)
        slen = int(0.16 * SAMPLE_RATE)
        scrape_raw = [rng.uniform(-1.0, 1.0) * math.exp(-k / (SAMPLE_RATE * 0.032)) for k in range(slen)]
        scrape = _biquad_bandpass(scrape_raw, 920.0 * pitch, 2.0)
        for k in range(slen):
            if si + k >= n:
                break
            lt = k / SAMPLE_RATE
            thump = math.sin(2.0 * math.pi * (86.0 * pitch - 38.0 * lt * 4.0) * lt) * math.exp(-lt * 26.0)
            click = math.sin(2.0 * math.pi * (280.0 * pitch) * lt) * math.exp(-lt * 65.0) * 0.4
            dry[si + k] += (thump * 0.95 + click + scrape[k] * 0.85) * amp

    out = dry[:]
    for delay_s, g in [(0.14, 0.30), (0.31, 0.18)]:
        d = int(delay_s * SAMPLE_RATE)
        for i in range(d, n):
            out[i] += dry[i - d] * g
    return normalize_peak(out, -1.6)


def synth_stalker_jumpscare(rng: random.Random) -> list[float]:
    """Sudden violent horror shriek + dissonant metallic screech + sub-bass slam (1.05s)."""
    dur = 1.05
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    ph_sub = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        # Sudden violent sub slam
        f_sub = 38.0 + 135.0 * math.exp(-t * 14.0)
        ph_sub += 2.0 * math.pi * f_sub / SAMPLE_RATE
        slam = soft_clip(math.sin(ph_sub) * 1.4, 3.0) * math.exp(-t * 4.2)

        # Dissonant shriek chord (piercing tritone cluster)
        atk = min(1.0, t / 0.006)
        env = atk * math.exp(-max(0.0, t - 0.14) * 3.1)
        wob = 1.0 + 0.045 * math.sin(2.0 * math.pi * 29.0 * t)
        shriek = (
            math.sin(2.0 * math.pi * 1180.0 * wob * t) * 0.55
            + math.sin(2.0 * math.pi * 1668.0 * wob * t) * 0.50
            + math.sin(2.0 * math.pi * 2410.0 * (2.0 - wob) * t) * 0.35
            + rng.uniform(-1.0, 1.0) * 0.65
        )
        scream = soft_clip(shriek * 1.45, 3.4) * env
        fade = min(1.0, (dur - t) / 0.08)
        out[i] = (slam * 0.85 + scream * 0.90) * fade
    return normalize_peak(out, -1.2)


def synth_pulse_reflect_glitch(rng: random.Random) -> list[float]:
    """Violent red-static ricochet zap + stuttering digital/horror glitch hum (1.35s)."""
    dur = 1.35
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    ph = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        # Ricochet downward zap in first 0.28s
        zap = 0.0
        if t < 0.30:
            zf = 1850.0 * math.exp(-t * 9.5) + 110.0
            ph += 2.0 * math.pi * zf / SAMPLE_RATE
            zap = soft_clip(math.sin(ph) * 1.2 + rng.uniform(-1.0, 1.0) * 0.55, 2.8) * math.exp(-t * 5.2)

        # Stuttering corrupted horror glitch bursts
        gate_idx = int(t * 18.0)
        stutter = 1.0 if ((gate_idx * 7 + 3) % 5 != 0) else 0.15
        crush_f = 92.0 + 38.0 * ((gate_idx * 13) % 7)
        glitch_tone = 1.0 if math.sin(2.0 * math.pi * crush_f * t) >= 0 else -1.0
        noise_burst = rng.uniform(-1.0, 1.0) * 0.65
        g_env = min(1.0, max(0.0, (t - 0.06) / 0.04)) * math.exp(-max(0.0, t - 0.20) * 1.45)
        glitch = (glitch_tone * 0.38 + noise_burst * 0.62) * stutter * g_env
        fade = min(1.0, (dur - t) / 0.10)
        out[i] = (zap * 0.85 + glitch * 0.72) * fade
    return normalize_peak(out, -1.2)


def synth_sentinel_shatter(rng: random.Random) -> list[float]:
    """Sharp glassy coral-stone shatter burst + cascading mini-cube clatter (0.95s)."""
    dur = 0.95
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    lp = 0.0
    # 16 mini-cube clatter ping times
    pings = [0.06 + rng.uniform(0.0, 0.52) for _ in range(16)]
    ping_freqs = [rng.uniform(1400.0, 4200.0) for _ in range(16)]
    ping_amps = [rng.uniform(0.28, 0.65) for _ in range(16)]
    for i in range(n):
        t = i / SAMPLE_RATE
        # Initial crisp glass/stone crack
        crack_env = math.exp(-t * 28.0) * min(1.0, t / 0.002)
        noise = rng.uniform(-1.0, 1.0)
        lp = lp * 0.78 + noise * 0.22
        hp = noise - lp
        crack = (hp * 1.25 + math.sin(2.0 * math.pi * 2450.0 * t) * 0.45 + math.sin(2.0 * math.pi * 165.0 * t) * 0.6) * crack_env

        # Cascading coral-obsidian mini-cube skitter/clinks
        clatter = 0.0
        for pt, pf, pa in zip(pings, ping_freqs, ping_amps):
            dt = t - pt
            if 0.0 <= dt < 0.09:
                pe = math.exp(-dt * 52.0) * min(1.0, dt / 0.0012)
                clatter += (math.sin(2.0 * math.pi * pf * dt) + 0.35 * math.sin(2.0 * math.pi * pf * 1.71 * dt)) * pe * pa * 0.28

        fade = min(1.0, (dur - t) / 0.06)
        out[i] = soft_clip((crack * 0.95 + clatter) * 1.1, 1.8) * fade
    return normalize_peak(out, -1.2)


def synth_sentinel_reform(rng: random.Random) -> list[float]:
    """Reverse-like magnetic crystalline pull rising into metallic-stone snap-lock (0.70s)."""
    dur = 0.70
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    ph = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        # Rising magnetic crystalline suction (0.0 -> 0.42s)
        pull = 0.0
        if t < 0.44:
            u = t / 0.44
            env = (u * u) * (1.0 if u < 0.96 else (1.0 - u) / 0.04)
            freq = 160.0 + 1320.0 * (u * u)
            ph += 2.0 * math.pi * freq / SAMPLE_RATE
            shimmer = (
                math.sin(ph) * 0.55
                + math.sin(ph * 1.5) * 0.30
                + math.sin(2.0 * math.pi * 880.0 * t + 3.0 * u) * 0.22
                + rng.uniform(-1.0, 1.0) * 0.18 * u
            )
            pull = shimmer * env * 0.85

        # Heavy metallic-stone lock-in snap (0.41s -> 0.70s)
        snap = 0.0
        if t >= 0.41:
            dt = t - 0.41
            s_env = math.exp(-dt * 16.0) * min(1.0, dt / 0.002)
            thud = math.sin(2.0 * math.pi * (145.0 * math.exp(-dt * 9.0) + 52.0) * dt) * 0.95
            chime = (
                math.sin(2.0 * math.pi * 784.0 * dt) * 0.38
                + math.sin(2.0 * math.pi * 1175.0 * dt) * 0.26
            ) * math.exp(-dt * 11.0)
            snap = (thud + chime) * s_env

        fade = min(1.0, (dur - t) / 0.05)
        out[i] = soft_clip((pull + snap) * 1.15, 2.0) * fade
    return normalize_peak(out, -1.2)


def _square(phase: float, duty: float = 0.5) -> float:
    return 1.0 if (phase % 1.0) < duty else -1.0


def _triangle(phase: float) -> float:
    t = phase % 1.0
    return 4.0 * t - 1.0 if t < 0.5 else 3.0 - 4.0 * t


def synth_arcade_hover(rng: random.Random) -> list[float]:
    """Snappy 8-bit square-wave cursor blip (880 Hz -> 1175 Hz, 45ms)."""
    dur = 0.045
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    ph = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 880.0 if t < 0.020 else 1175.0
        ph += freq / SAMPLE_RATE
        env = min(1.0, t / 0.002) * min(1.0, (dur - t) / 0.008)
        out[i] = _square(ph, 0.25) * env * 0.72 + _triangle(ph * 0.5) * env * 0.22
    return normalize_peak(out, -1.5)


def synth_arcade_click(rng: random.Random) -> list[float]:
    """Tactile arcade microswitch click + bright 3-note chiptune chirp (523 -> 784 -> 1046 Hz, 95ms)."""
    dur = 0.095
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    ph = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        click = rng.uniform(-1.0, 1.0) * math.exp(-t * 320.0) * 0.65 if t < 0.012 else 0.0
        if t < 0.028:
            freq = 523.25
        elif t < 0.058:
            freq = 783.99
        else:
            freq = 1046.50
        ph += freq / SAMPLE_RATE
        env = min(1.0, t / 0.002) * min(1.0, (dur - t) / 0.014)
        out[i] = click + (_square(ph, 0.5) * 0.62 + _triangle(ph) * 0.28) * env
    return normalize_peak(out, -1.2)


def synth_arcade_start(rng: random.Random) -> list[float]:
    """Iconic retro 'COIN INSERTED + GAME START!' chiptune fanfare (~0.65s)."""
    dur = 0.65
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    ph_lead = 0.0
    ph_bass = 0.0
    # 0.00-0.08: B5 (988Hz), 0.08-0.23: E6 (1319Hz) coin chime; 0.24-0.65: ascending C5-E5-G5-C6 fanfare
    notes = [
        (0.00, 0.075, 987.77, 0.25, 0.0),
        (0.075, 0.225, 1318.51, 0.25, 0.0),
        (0.24, 0.315, 523.25, 0.50, 130.81),
        (0.315, 0.39, 659.25, 0.50, 164.81),
        (0.39, 0.465, 783.99, 0.50, 196.00),
        (0.465, 0.645, 1046.50, 0.50, 261.63),
    ]
    for i in range(n):
        t = i / SAMPLE_RATE
        val = 0.0
        for st, en, freq, duty, bfreq in notes:
            if st <= t < en:
                lt = t - st
                ld = en - st
                env = min(1.0, lt / 0.003) * math.exp(-lt * (4.2 if ld > 0.12 else 6.0))
                if en >= 0.64:
                    env *= min(1.0, (en - t) / 0.05)
                ph_lead += freq / SAMPLE_RATE
                val += _square(ph_lead, duty) * 0.58 * env
                if bfreq > 0.0:
                    ph_bass += bfreq / SAMPLE_RATE
                    val += _triangle(ph_bass) * 0.48 * env
                break
        if t < 0.006:
            val += rng.uniform(-1.0, 1.0) * math.exp(-t * 500.0) * 0.35
        out[i] = val
    return normalize_peak(out, -1.2)


def synth_arcade_back() -> list[float]:
    """Short descending retro blip (660 Hz -> 440 Hz, 60ms)."""
    dur = 0.060
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    ph = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 659.25 if t < 0.028 else 440.0
        ph += freq / SAMPLE_RATE
        env = min(1.0, t / 0.002) * min(1.0, (dur - t) / 0.012)
        out[i] = _square(ph, 0.35) * 0.68 * env + _triangle(ph) * 0.20 * env
    return normalize_peak(out, -1.5)


def synth_arcade_poweron(rng: random.Random) -> list[float]:
    """Classic 'just turned on the arcade machine' CRT power-on sound (~1.25s):
    mechanical toggle clunk + degauss coil hum + high-voltage tube whine + ROM boot blip."""
    dur = 1.25
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    ph_whine = 0.0
    ph_degauss = 0.0
    ph_blip = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        val = 0.0
        # 1. Heavy mechanical arcade cabinet power switch clunk (0.00 -> 0.09s)
        if t < 0.09:
            clunk = math.sin(2.0 * math.pi * (140.0 * math.exp(-t * 28.0) + 52.0) * t) * math.exp(-t * 36.0)
            snap = rng.uniform(-1.0, 1.0) * math.exp(-t * 140.0) * 0.9
            val += (clunk * 0.95 + snap * 0.55)
        # 2. Iconic CRT degauss coil 'BWOOOM' hum/wobble (0.05 -> 0.65s)
        if 0.05 <= t < 0.72:
            lt = t - 0.05
            deg_f = 58.0 + 36.0 * math.exp(-lt * 5.2) * math.sin(2.0 * math.pi * 11.0 * lt)
            ph_degauss += 2.0 * math.pi * deg_f / SAMPLE_RATE
            deg_env = min(1.0, lt / 0.025) * math.exp(-lt * 3.8)
            val += (math.sin(ph_degauss) * 0.75 + math.sin(ph_degauss * 2.0) * 0.35 + math.sin(ph_degauss * 3.0) * 0.14) * deg_env * 0.72
        # 3. High-voltage CRT flyback tube charge-up whine (0.18 -> 1.05s)
        if 0.18 <= t < 1.10:
            lt = t - 0.18
            u = min(1.0, lt / 0.85)
            whine_f = 1350.0 + 5400.0 * (u ** 0.62)
            ph_whine += 2.0 * math.pi * whine_f / SAMPLE_RATE
            w_env = min(1.0, lt / 0.08) * math.exp(-max(0.0, lt - 0.45) * 3.2)
            static = rng.uniform(-1.0, 1.0) * 0.06 * math.exp(-lt * 2.4)
            val += (math.sin(ph_whine) * 0.16 + static) * w_env
        # 4. Crisp arcade ROM boot 'OK' double-chime (0.82 -> 1.22s: G5 -> C6)
        if 0.82 <= t < 1.22:
            lt = t - 0.82
            bf = 783.99 if lt < 0.09 else 1046.50
            b_lt = lt if lt < 0.09 else (lt - 0.09)
            ph_blip += bf / SAMPLE_RATE
            b_env = min(1.0, b_lt / 0.004) * math.exp(-b_lt * (10.0 if lt < 0.09 else 6.5))
            val += (_square(ph_blip, 0.25) * 0.48 + _triangle(ph_blip * 0.5) * 0.28) * b_env
        fade = min(1.0, (dur - t) / 0.05)
        out[i] = soft_clip(val * fade, 1.65)
    return normalize_peak(out, -1.2)


def synth_gameover_sad(rng: random.Random) -> list[float]:
    """Melancholic slow minor-key piano/music-box Game Over loop (Am -> F -> Dm -> E7, ~15.2s)."""
    dur = 15.2
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    # Chords: Am (0-3.8s), F (3.8-7.6s), Dm (7.6-11.4s), E7 (11.4-15.2s)
    chords = [
        (0.0,  [220.00, 261.63, 329.63]), # Am
        (3.8,  [174.61, 220.00, 261.63]), # F
        (7.6,  [146.83, 220.00, 293.66]), # Dm
        (11.4, [164.81, 207.65, 246.94, 293.66]), # E7
    ]
    # Sparse descending music-box / piano notes
    melody = [
        (0.30, 523.25), (1.25, 493.88), (2.20, 440.00), (3.10, 329.63),
        (4.10, 440.00), (5.05, 392.00), (6.00, 349.23), (6.95, 261.63),
        (7.90, 349.23), (8.85, 329.63), (9.80, 293.66), (10.75, 220.00),
        (11.70, 329.63), (12.60, 293.66), (13.45, 246.94), (14.20, 207.65),
    ]
    # Soft warm pad chords
    for st, freqs in chords:
        i0 = int(st * SAMPLE_RATE)
        i1 = min(n, int((st + 4.3) * SAMPLE_RATE))
        for i in range(i0, i1):
            lt = (i - i0) / SAMPLE_RATE
            env = min(1.0, lt / 0.85) * math.exp(-max(0.0, lt - 2.6) * 1.15)
            s = 0.0
            for f in freqs:
                s += math.sin(2.0 * math.pi * f * lt) * 0.14
                s += math.sin(2.0 * math.pi * (f * 0.5) * lt) * 0.09
                s += math.sin(2.0 * math.pi * (f * 1.003) * lt) * 0.05
            out[i] += s * env
    # Delicate piano/music-box melody
    for st, f in melody:
        i0 = int(st * SAMPLE_RATE)
        i1 = min(n, int((st + 2.8) * SAMPLE_RATE))
        for i in range(i0, i1):
            lt = (i - i0) / SAMPLE_RATE
            atk = min(1.0, lt / 0.012)
            env = atk * math.exp(-lt * 1.45)
            tone = (
                math.sin(2.0 * math.pi * f * lt) * 0.62
                + math.sin(2.0 * math.pi * f * 2.0 * lt) * 0.24 * math.exp(-lt * 2.4)
                + math.sin(2.0 * math.pi * f * 3.0 * lt) * 0.08 * math.exp(-lt * 4.5)
            )
            out[i] += tone * env * 0.42
    # Gentle hall reverb (multi-tap feedback delay) + seamless fade boundaries
    reverb = out[:]
    for delay_ms, gain in [(180, 0.28), (340, 0.20), (590, 0.14), (860, 0.09)]:
        d = int(SAMPLE_RATE * delay_ms / 1000.0)
        for i in range(d, n):
            reverb[i] += out[i - d] * gain
    # Tiny subtle vinyl/air hush (fixed seed)
    for i in range(n):
        t = i / SAMPLE_RATE
        edge = min(1.0, t / 0.35, (dur - t) / 0.55)
        reverb[i] = soft_clip((reverb[i] + rng.uniform(-1.0, 1.0) * 0.004) * edge, 1.25)
    return normalize_peak(reverb, -1.5)


def synth_sentinel_throw(rng: random.Random) -> list[float]:
    """Crystalline-electric charge-up zip + energetic hurl whoosh (0.55s)."""
    dur = 0.55
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    ph = 0.0
    lp = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        if t < 0.32:
            u = t / 0.32
            freq = 320.0 + 1850.0 * (u * u)
            ph += 2.0 * math.pi * freq / SAMPLE_RATE
            env = min(1.0, t / 0.01) * (0.4 + 0.6 * u)
            tone = (math.sin(ph) * 0.65 + _square(ph / (2.0 * math.pi), 0.3) * 0.25) * env
            out[i] = tone * 0.85
        else:
            dt = t - 0.32
            noise = rng.uniform(-1.0, 1.0)
            lp = lp * 0.72 + noise * 0.28
            whoosh = (lp * 1.1 + math.sin(2.0 * math.pi * (1400.0 * math.exp(-dt * 9.0) + 180.0) * dt) * 0.55) * math.exp(-dt * 8.5)
            out[i] = whoosh
    return normalize_peak(out, -1.2)


def synth_sentinel_shock_hit(rng: random.Random) -> list[float]:
    """Crisp non-lethal electric arc snap + buzzing zap decay (0.65s)."""
    dur = 0.65
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    ph = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        snap = rng.uniform(-1.0, 1.0) * math.exp(-t * 36.0) * 1.2
        freq = 120.0 + 480.0 * math.exp(-t * 6.5) + 90.0 * math.sin(2.0 * math.pi * 42.0 * t)
        ph += freq / SAMPLE_RATE
        buzz = (_square(ph, 0.25) * 0.58 + rng.uniform(-1.0, 1.0) * 0.42) * math.exp(-t * 4.8)
        fade = min(1.0, (dur - t) / 0.05)
        out[i] = soft_clip((snap + buzz * 0.85) * 1.15, 2.2) * fade
    return normalize_peak(out, -1.2)


def synth_player_spawn_retro(rng: random.Random) -> list[float]:
    """Classic NES/arcade 8-bit materialization warp-in sweep (220->660->1100->1320 Hz)
    with fast shimmer vibrato and bright chiptune lock-in chime (~0.85s)."""
    dur = 0.85
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    ph_lead = 0.0
    ph_sub = 0.0
    ph_chime = 0.0

    # Stepped ascending warp beam segments (0.00s -> 0.58s)
    segments = [
        (0.00, 0.145, 220.0, 440.0, 0.25),
        (0.145, 0.29, 440.0, 660.0, 0.25),
        (0.29, 0.435, 660.0, 1100.0, 0.50),
        (0.435, 0.58, 1100.0, 1320.0, 0.50),
    ]

    for i in range(n):
        t = i / SAMPLE_RATE
        val = 0.0
        if t < 0.58:
            for st, en, f0, f1, duty in segments:
                if st <= t < en:
                    u = (t - st) / (en - st)
                    base_f = f0 + (f1 - f0) * (u ** 0.85)
                    # Fast retro shimmer vibrato (~26 Hz)
                    vib = 1.0 + 0.045 * math.sin(2.0 * math.pi * 26.0 * t)
                    freq = base_f * vib
                    ph_lead += freq / SAMPLE_RATE
                    ph_sub += (base_f * 0.5) / SAMPLE_RATE
                    # Retro stutter shimmer envelope
                    atk = min(1.0, t / 0.012)
                    shimmer = 0.82 + 0.18 * _square(t * 28.0, 0.5)
                    val = (_square(ph_lead, duty) * 0.58 + _triangle(ph_sub) * 0.34) * atk * shimmer
                    break
            # Subtle 8-bit beam sparkle noise
            if t > 0.04:
                val += rng.uniform(-1.0, 1.0) * 0.07 * (t / 0.58)
        else:
            # Crisp bright chiptune lock-in chime (0.58s -> 0.85s: C6 + E6 + G6 arpeggiated sparkle)
            lt = t - 0.58
            ch_env = min(1.0, lt / 0.004) * math.exp(-lt * 8.5)
            if lt < 0.055:
                cf = 1046.50  # C6
            elif lt < 0.11:
                cf = 1318.51  # E6
            else:
                cf = 1567.98  # G6
            ph_chime += cf / SAMPLE_RATE
            ph_sub += 523.25 / SAMPLE_RATE
            val = (_square(ph_chime, 0.25) * 0.62 + _triangle(ph_sub) * 0.40) * ch_env
            val += math.sin(2.0 * math.pi * cf * 2.0 * lt) * 0.16 * math.exp(-lt * 14.0)

        fade = min(1.0, (dur - t) / 0.04)
        out[i] = soft_clip(val * fade, 1.6)
    return normalize_peak(out, -1.2)


def main() -> None:
    rng = random.Random(42)

    bell1 = synth_bronze_bell([0.0], 3.2)
    bell3 = synth_bronze_bell([0.0, 0.52, 1.04], 3.8)
    deliver = synth_relic_deliver(rng)
    alert = synth_sentinel_alert(rng)

    clips = {
        "pulse_blast": synth_pulse_blast(rng),
        "ocean_ambient": synth_ocean_ambient(rng),
        "bell_1st": bell1,
        "bell_strike": bell1,
        "bell_3rd": bell3,
        "lantern_toggle": synth_lantern_toggle(rng),
        "grapple_fire": synth_grapple_fire(rng),
        "relic_pickup": synth_relic_pickup(rng),
        "relic_drop": synth_relic_drop(rng),
        "relic_deliver": deliver,
        "relic_extract": deliver,
        "beacon_ignite": synth_beacon_ignite(),
        "sentinel_alert": alert,
        "sentinel_hit": alert,
        "sentinel_stun": synth_sentinel_stun(),
        "sentinel_shatter": synth_sentinel_shatter(rng),
        "sentinel_reform": synth_sentinel_reform(rng),
        "arcade_hover": synth_arcade_hover(rng),
        "arcade_click": synth_arcade_click(rng),
        "arcade_start": synth_arcade_start(rng),
        "arcade_back": synth_arcade_back(),
        "arcade_poweron": synth_arcade_poweron(rng),
        "gameover_sad": synth_gameover_sad(rng),
        "sentinel_throw": synth_sentinel_throw(rng),
        "sentinel_shock_hit": synth_sentinel_shock_hit(rng),
        "player_spawn_retro": synth_player_spawn_retro(rng),
        "ui_click": synth_ui_click(),
        "upgrade_buy": synth_upgrade_buy(),
        "tide_alarm": synth_tide_alarm(),
        "pickaxe_hit": synth_pickaxe_hit(rng),
        "smelter_lava": synth_smelter_lava(rng),
        "mold_cool": synth_mold_cool(rng),
        "gate_open": synth_gate_open(rng),
        "stalker_hiss": synth_stalker_hiss(rng),
        "stage2_chase": synth_stage2_chase(rng),
        "stage2_escape": synth_stage2_escape(),
        "cavern_ambient": synth_cavern_ambient(rng),
        "stalker_roar": synth_stalker_roar(rng),
        "stalker_footsteps": synth_stalker_footsteps(rng),
        "stalker_jumpscare": synth_stalker_jumpscare(rng),
        "pulse_reflect_glitch": synth_pulse_reflect_glitch(rng),
    }

    # If owner's eletricity.mp3 is present, skip overwriting pulse_blast.ogg (generated from eletricity.mp3)
    if os.path.exists(os.path.join(OUT_DIR, "eletricity.mp3")):
        clips.pop("pulse_blast", None)

    print(f"Generating {len(clips)} deterministic DSP audio assets (seed=42, peak <= -1.0 dBFS)...")
    for name, samples in clips.items():
        peak_db, rms_db = write_wav_and_ogg(name, samples)
        print(f"  {name:<16} -> {name}.ogg | peak={peak_db:6.2f} dBFS | rms={rms_db:6.2f} dBFS | dur={len(samples)/SAMPLE_RATE:.2f}s")
    print("ALL AUDIO ASSETS VERIFIED CLEAN (0 clipping, peak <= -1.0 dBFS).")


if __name__ == "__main__":
    main()
