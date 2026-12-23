"""SOFT-KERNEL SYNTHWAVE, game arrangement adapted from render_music.py.

Run from the repository with Python 3.10+, numpy and FFmpeg (libvorbis).
All stems of a bank share one downbeat, length and gain calibration.
"""
import argparse
from pathlib import Path
import subprocess
import numpy as np

from synth import (SR, TAU, add, additive, band_noise, db, fade, fft_filter, fm_tone,
                   hat, kick, level_to_rms, midi, noise_sweep, note, nsamp, osc_const,
                   pad_chord, peak_db, phase_of, reverb, rms_db, sidechain_env, smoothstep, snare,
                   soft_clip, tom, tone_shape)


OUTPUT = Path(__file__).resolve().parents[2] / "assets/audio/music"
RATE = 32000
PREROLL = 4
SNARE = db(-3.5)
COMBAT = [
    ["D3", "F3", "A3", "C4", "E4"], ["Bb2", "D3", "F3", "A3", "C4"],
    ["F3", "A3", "C4", "E4", "G4"], ["C3", "E3", "G3", "D4"],
]
BOSS = [
    ["D3", "F3", "A3", "D4"], ["Eb3", "G3", "Bb3", "Eb4"],
    ["D3", "F3", "A3", "D4"], ["C3", "E3", "G3", "C4"],
]


def encode(name, pcm, frames, quality=0.6):
    # The resampler rounds up some ratios. Trim all stems to the same granule.
    path = OUTPUT / (name + ".ogg")
    cmd = [args.ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
           "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "pipe:0",
           "-af", f"aresample={RATE},apad,atrim=end_sample={frames}",
           "-c:a", "libvorbis", "-q:a", str(quality), "-fflags", "+bitexact",
           "-flags:a", "+bitexact", str(path)]
    subprocess.run(cmd, input=pcm.astype("<f4").tobytes(), check=True)
    print(name, frames, round(rms_db(pcm), 2), path.stat().st_size, flush=True)


def loop_bank(bpm, bars, target, layers):
    # Pre-roll fills releases, convolution tails and rhythmic delays. Splice
    # the final fraction of a bar into the matching pre-roll (no fade to zero).
    length = nsamp(bars * 240 / bpm)
    start = nsamp(PREROLL * 240 / bpm) - nsamp(0.025)
    overlap = nsamp(0.24)
    blend = np.sin(np.linspace(0, np.pi/2, overlap))[:, None] ** 2
    total = np.zeros((length, 2))
    parts = {}
    for name, raw in layers.items():
        part = raw[start:start + length].copy()
        part[-overlap:] += (raw[start-overlap:start] - part[-overlap:]) * blend
        part = fft_filter(part, hi=11000.0, order=1)
        part = soft_clip(part * 1.06, 0.9)
        part = tone_shape(part, cut_fc=320, cut_db=-3.5 if bpm == 132 else -2.5,
                          cut_q=0.8, shelf_fc=1500, shelf_db=3.5)
        parts[name] = part
        total += part
    g = db(min(target - rms_db(total), -1.5 - max(peak_db(x) for x in [total, *parts.values()])))
    for name, part in parts.items():
        encode(name, part * g, round(bars * 240 / bpm * RATE), 1.5 if name == "menu" else 0.6)


def space(send, amount, seed, decay=1.9):
    wet = reverb(send, decay=decay, mix=1.0, predelay=0.02, seed=seed,
                 hi=3400.0, stereo_out=True)
    return wet[:len(send)] * amount


def add_glass(buf, midi_note, start, gain, pan=0.0, dur=0.7, amp_tau=0.22, cutoff=3800.0, delay_bus=None):
    f = midi(midi_note)
    n = nsamp(dur)
    tt = np.arange(n) / SR
    env = np.minimum(tt / 0.003, 1.0) * np.exp(-tt / amp_tau)
    # sine + soft octave + gentle FM colour
    ph = TAU * f * tt
    sig = np.sin(ph) * 0.78 + np.sin(2.0 * ph) * 0.16 * np.exp(-tt / (amp_tau * 0.45))
    sig += np.sin(ph + 0.55 * np.exp(-tt / 0.045) * np.sin(2.0 * ph)) * 0.32
    sig = fft_filter(sig * env, hi=cutoff, order=2)
    sig = fade(sig, 0.001, 0.03)
    add(buf, sig, start, gain, pan)
    if delay_bus is not None:
        add(delay_bus, sig, start, gain, pan)


def add_ep(buf, midi_note, start, gain, pan=0.0, dur=0.9, amp_tau=0.35):
    """Soft FM electric-piano-ish mallet."""
    f = midi(midi_note)
    sig = fm_tone(f, dur, ratio=2.0, index=0.55, index_tau=0.08, attack=0.004, amp_tau=amp_tau)
    sig += 0.28 * np.sin(TAU * f * np.arange(len(sig)) / SR) * np.exp(-np.arange(len(sig)) / SR / (amp_tau * 1.2))
    sig = fft_filter(sig, hi=3200.0, order=2)
    add(buf, fade(sig, 0.002, 0.04), start, gain, pan)


def add_lead(buf, midi_note, start, dur, gain, pan=0.0, cutoff=2400.0, vibrato=True,
             attack=0.018, release=0.07, kind_mix=0.3):
    f = midi(midi_note)
    n = nsamp(dur + release)
    tt = np.arange(n) / SR
    fcurve = np.full(n, f)
    if vibrato:
        depth = 0.085 * smoothstep((tt - 0.12) / 0.35) * (0.75 + 0.25 * np.sin(TAU * 5.1 * tt))
        fcurve = f * 2.0 ** (depth / 12.0)
    ph = phase_of(fcurve, SR)
    saw = additive(ph, "saw", cutoff=cutoff, fmax=f, max_harm=18)
    tri = additive(ph, "tri", cutoff=cutoff, fmax=f, max_harm=10)
    sig = saw * (1.0 - kind_mix) + tri * kind_mix
    env = np.minimum(tt / max(attack, 1e-4), 1.0) * np.minimum((dur + release - tt) / max(release, 1e-4), 1.0)
    env = np.clip(env, 0.0, 1.0) * (0.84 + 0.16 * np.exp(-tt / 0.15))
    sig = fft_filter(sig * env, hi=3200.0, order=2)
    add(buf, fade(sig, 0.004, 0.02), start, gain, pan)


def add_warm_ep(buf, midi_note, start, dur, gain, cutoff=1100.0, pan=0.0, attack=0.01, tau=0.25):
    f = midi(midi_note)
    sig = osc_const(f, dur, "warm", cutoff=cutoff, max_harm=24)
    tt = np.arange(len(sig)) / SR
    env = np.minimum(tt / attack, 1.0) * np.exp(-tt / tau)
    env *= np.minimum((dur - tt) / 0.04, 1.0)
    add(buf, fade(sig * env, 0.002, 0.015), start, gain, pan)

def add_ping_delay(track: np.ndarray, delay_s: float, fb: float = 0.32, repeats: int = 3) -> np.ndarray:
    out = track.copy()
    d = int(round(delay_s * SR))
    for i in range(1, repeats + 1):
        s = i * d
        if s >= track.shape[0]:
            break
        g = fb ** i
        seg = track[:track.shape[0] - s]
        # swap L/R each repeat for width
        out[s:, 0] += seg[:, 1] * g
        out[s:, 1] += seg[:, 0] * g
    return out

def render_menu():
    bpm = 84.0
    beat = 60.0 / bpm
    bar = 4.0 * beat
    n_bars = 24 + PREROLL
    N = nsamp(n_bars * bar)
    dry = np.zeros((N, 2))
    send = np.zeros((N, 2))
    bell = np.zeros((N, 2))

    chords = COMBAT
    bass_roots = ["D2", "Bb1", "F2", "C2"]

    for b in range(n_bars):
        t0 = b * bar
        ch = [note(x) for x in chords[b % 4]]
        pad = pad_chord([m + 12 for m in ch], bar - 0.04, cutoff=2200.0, gain=0.42, attack=0.5, release=1.1,
                        detune_cents=6.0, kind="warm", seed=10 + b)
        add(dry, pad, t0)
        add(send, pad, t0, 0.36)
        # warm sub pulse on beat 1, long decay
        root = midi(note(bass_roots[b % 4]))
        dur = bar * 0.96
        tt = np.arange(nsamp(dur)) / SR
        env = np.minimum(tt / 0.25, 1.0) * np.exp(-tt / 1.5) * np.minimum((dur - tt) / 0.3, 1.0)
        sub = np.sin(TAU * root * tt) * 0.8 + np.sin(TAU * root * 2 * tt) * 0.2
        sub = fft_filter(sub * env, hi=240.0, order=2)
        add(dry, fade(sub, 0.05, 0.08), t0, 0.20)

    # Sparse glass motif (Singularity Cell D-F-A-C) with long echoes.
    motifs = [
        (1, 0.0, "D5"), (1, 1.0, "F5"), (1, 2.0, "A5"), (1, 3.0, "C6"),
        (3, 0.0, "A5"), (3, 1.5, "G5"), (3, 2.5, "A5"),
        (5, 0.0, "D5"), (5, 1.0, "F5"), (5, 2.0, "A5"), (5, 3.0, "C6"),
        (7, 0.0, "E6"), (7, 1.5, "C6"), (7, 2.5, "A5"),
        (9, 0.0, "D5"), (9, 1.0, "F5"), (9, 2.0, "A5"), (9, 3.0, "C6"),
        (11, 0.0, "A5"), (11, 1.5, "F5"), (11, 2.5, "D5"),
    ]
    motifs += [(b + 12, bt, pitch) for b, bt, pitch in motifs]
    motifs += [(b + 24, bt, pitch) for b, bt, pitch in motifs if b < 4]
    for idx, (b, bt, name) in enumerate(motifs):
        t0 = b * bar + bt * beat
        m = note(name)
        f = midi(m)
        dur = 1.7
        n = nsamp(dur)
        tt = np.arange(n) / SR
        env = np.minimum(tt / 0.012, 1.0) * np.exp(-tt / 0.55)
        ph = TAU * f * tt
        sig = np.sin(ph) * 0.72 + np.sin(2 * ph) * 0.12 * np.exp(-tt / 0.18)
        sig += 0.28 * np.sin(ph + 0.5 * np.exp(-tt / 0.22) * np.sin(2.01 * ph))
        sig = fft_filter(sig * env, hi=3500.0, order=2)
        g = 0.185 if idx != 3 else 0.21
        add(bell, sig, t0, g, pan=(-0.28 if idx % 2 == 0 else 0.28))

    bell_d = add_ping_delay(bell, delay_s=0.75 * beat, fb=0.34, repeats=4)
    add(dry, bell_d, 0.0, 1.0)
    add(send, bell_d, 0.0, 0.55)

    # Air / tape bed.
    rng = np.random.default_rng(31)
    air = fft_filter(rng.standard_normal(N), lo=100.0, hi=1200.0, order=1)
    air /= (np.sqrt(np.mean(air * air)) + 1e-12)
    dry[:, 0] += air * 0.012
    dry[:, 1] += np.roll(air, 300) * 0.012
    # soft neon "air" hiss in the 2.4-6.5 kHz band for gentle top-end presence
    hiss = band_noise(N / SR, 2400.0, 6500.0, 77, 2)
    hiss /= (np.sqrt(np.mean(hiss * hiss)) + 1e-12)
    lfo = 0.62 + 0.38 * np.sin(TAU * 0.07 * np.arange(N) / SR + 0.4)
    hiss = hiss * lfo
    dry[:, 0] += hiss * 0.0075
    dry[:, 1] += np.roll(hiss, 173) * 0.0075

    dry += space(send, 0.62, 71, 2.4)
    loop_bank(bpm, 24, -19.5, {"menu": dry})


def render_combat():
    bpm = 110.0
    beat = 60.0 / bpm
    bar = 4.0 * beat
    step16 = beat / 4.0
    n_bars = 32 + PREROLL
    N = nsamp(n_bars * bar)
    chords = COMBAT
    roots = [38, 34, 41, 36]

    pad_track = np.zeros((N, 2))
    arp_track = np.zeros((N, 2))
    kick_track = np.zeros((N, 2))
    bass_track = np.zeros((N, 2))
    drive_track = np.zeros((N, 2))
    lead_track = np.zeros((N, 2))
    surge_track = np.zeros((N, 2))
    send = np.zeros((N, 2))

    sc_pad = sidechain_env(N, bpm, depth=0.42, tau=0.13)
    sc_bass = sidechain_env(N, bpm, depth=0.30, tau=0.10)

    arp_pattern = [0, 1, 2, 3, 4, 3, 2, 1, 0, 2, 1, 3, 2, 4, 3, 2]
    for b in range(n_bars):
        t0 = b * bar
        ch = [note(x) for x in chords[b % 4]]
        root = roots[b % 4]

        # Pad
        pad = pad_chord(ch, bar - 0.03, cutoff=2400.0, gain=0.46, attack=0.16, release=0.5,
                        detune_cents=8.0, kind="warm", seed=100 + b)
        add(pad_track, pad, t0)
        add(send, pad, t0, 0.18)

        # 16th glass arp (low level, always-on pulse)
        tones = [m + 12 for m in ch]
        for s in range(16):
            m = tones[arp_pattern[s] % len(tones)]
            add_glass(arp_track, m, t0 + s * step16, 0.135, pan=(-0.22 if s % 2 == 0 else 0.22),
                      dur=0.55, amp_tau=0.12, cutoff=4300.0)
        # add tiny octave answer on second half of each bar
        for s in (6, 14):
            add_glass(arp_track, tones[(s // 2) % len(tones)] + 12, t0 + s * step16, 0.060,
                      pan=0.3 if s == 6 else -0.3, dur=0.45, amp_tau=0.10, cutoff=4500.0)

        # Soft 4-on-floor kick
        for bt in range(4):
            add(kick_track, kick(dur=0.34, f_hi=120, f_lo=52, tau=0.13, click=0.18, seed=200 + b * 4 + bt),
                t0 + bt * beat, 0.44)

        # Drive: analog bass 8ths with octave jumps
        bass_pat = [0, 0, 12, 0, 7, 0, 12, 0]
        for e in range(8):
            f = midi(root + bass_pat[e])
            dur = beat * 0.42
            n = nsamp(dur)
            tt = np.arange(n) / SR
            env = np.minimum(tt / 0.005, 1.0) * np.exp(-tt / 0.20) * np.minimum((dur - tt) / 0.025, 1.0)
            saw = additive(phase_of(np.full(n, f), SR), "saw", cutoff=850.0, fmax=f, max_harm=20)
            sub = np.sin(TAU * f * tt) * 0.30
            sig = fft_filter((saw * 0.82 + sub) * env, hi=1250.0, order=2)
            add(bass_track, fade(sig, 0.003, 0.01), t0 + e * beat * 0.5, 0.33, pan=0.0)

        # Snare on 2 and 4; gated & soft
        for bt in (1, 3):
            add(drive_track, snare(dur=0.40, seed=300 + b * 4 + bt, gated=0.24, body=0.34),
                t0 + bt * beat, 0.31 * SNARE, pan=0.0)

        # Hats (8ths, light) + ghost 16ths
        for e in range(8):
            acc = 0.175 if e % 2 == 1 else 0.13
            add(drive_track, hat(dur=0.075, seed=400 + b * 8 + e, tau=0.021),
                t0 + e * beat * 0.5, acc, pan=0.24 if e % 2 == 0 else -0.24)
        for s in (3, 7, 11, 15):
            add(drive_track, hat(dur=0.055, seed=500 + b * 16 + s, tau=0.015),
                t0 + s * step16, 0.060, pan=(-0.3 if s % 8 == 3 else 0.3))

        # Tom fill at ends of 4-bar phrases
        if b % 4 == 3:
            for k, fr in enumerate((150.0, 120.0, 95.0)):
                add(drive_track, tom(fr, dur=0.32, seed=600 + b + k),
                    t0 + (3.0 + 0.25 * k) * beat, 0.22, pan=(-0.25 + 0.25 * k))

    pad_track *= sc_pad[:, None]
    bass_track *= sc_bass[:, None]
    drive_track += bass_track

    # Rotate the response every second phrase. Gain follows the game.
    phrase = [
        [(0.0, "D5", 1.5), (1.5, "F5", 0.75), (2.25, "A5", 1.0), (3.25, "C6", 1.25)],
        [(0.0, "B5", 1.5), (1.5, "A5", 1.0), (2.5, "G5", 0.75), (3.25, "A5", 1.25)],
        [(0.0, "D5", 1.5), (1.5, "F5", 0.75), (2.25, "E5", 1.0), (3.25, "D5", 1.25)],
        [(0.0, "C5", 1.0), (1.0, "D5", 1.25), (2.25, "A4", 2.0)],
    ]
    for cyc in range(n_bars // 4):
        for pb, notes in enumerate(phrase):
            b = cyc * 4 + pb
            if b >= n_bars:
                break
            t0 = b * bar
            for bt, name, d in notes:
                if cyc % 2 == 0 and pb == 3:
                    name = {"C5": "E5", "D5": "C5", "A4": "G4"}[name]
                add_lead(lead_track, note(name), t0 + bt * beat, d * beat * 0.88, 0.185,
                         pan=0.08, cutoff=2850.0, kind_mix=0.35)
    lead_track = add_ping_delay(lead_track, 0.75 * beat, fb=0.28, repeats=2)


    # Surge layer: double-time glass arp (octave up), low tom pulse, gated saw stabs.
    for b in range(n_bars):
        t0 = b * bar
        ch = [note(x) for x in chords[b % 4]]
        top = [m + 24 for m in ch[:4]]  # D6..C7 region, only soft glass
        for s in range(16):
            m = top[arp_pattern[s] % len(top)]
            add_glass(surge_track, m, t0 + s * step16, 0.074,
                      pan=(-0.34 if s % 2 == 0 else 0.34), dur=0.38, amp_tau=0.085, cutoff=3900.0)
        # low tom answers
        for bt in (1.5, 2.75):
            add(surge_track, tom(112.0 if bt < 2 else 92.0, dur=0.28, seed=800 + b), t0 + bt * beat, 0.22, pan=-0.2)
        # gated saw stabs on offbeats
        for e in (1, 3, 5, 7):
            ts = t0 + e * beat * 0.5
            n = nsamp(beat * 0.34)
            tt = np.arange(n) / SR
            env = np.minimum(tt / 0.008, 1.0) * np.exp(-tt / 0.07) * np.minimum((beat * 0.34 - tt) / 0.02, 1.0)
            for j, m in enumerate(ch[-3:]):
                f = midi(m + 12)
                saw = additive(phase_of(np.full(n, f), SR), "saw", cutoff=2650.0, fmax=f, max_harm=24)
                add(surge_track, fade(saw * env, 0.003, 0.01), ts, 0.074, pan=(-0.25 if j % 2 == 0 else 0.25))

    # Keep pre-fader reverb out of the lead mute and the transition cue.
    base = pad_track + arp_track + kick_track * 0.9 + space(send, 0.375, 121)
    lead_track += space(lead_track, 0.38 * 0.375, 121)
    loop_bank(bpm, 32, -17.5, {
        "base": base, "drive": drive_track * 0.95,
        "lead": lead_track * 0.95, "surge": surge_track * 0.90,
    })


def render_boss():
    bpm = 132.0
    beat = 60.0 / bpm
    bar = 4.0 * beat
    step16 = beat / 4.0
    n_bars = 32 + PREROLL
    N = nsamp(n_bars * bar)

    chords = BOSS
    roots = [38, 39, 38, 36]

    b1 = np.zeros((N, 2))
    b2 = np.zeros((N, 2))
    b3 = np.zeros((N, 2))
    send = np.zeros((N, 2))

    tension = np.zeros_like(b3)
    sc = sidechain_env(N, bpm, depth=0.28, tau=0.095)
    pad_track = np.zeros((N, 2))

    ost = [0, 0, 0, 0, 0, 0, 12, 0, 0, 0, 0, 0, 0, 0, 7, 0]
    arp_pat = [0, 1, 2, 3, 2, 1, 0, 2, 3, 2, 1, 0, 1, 2, 3, 2]

    for b in range(n_bars):
        t0 = b * bar
        ch = [note(x) for x in chords[b % 4]]
        root = roots[b % 4]

        # Dark pad
        pad = pad_chord(ch, bar - 0.02, cutoff=1800.0, gain=0.40, attack=0.12, release=0.38,
                        detune_cents=9.0, kind="warm", seed=1100 + b)
        add(pad_track, pad, t0)
        pad_hi = pad_chord([m + 12 for m in ch[:3]], bar - 0.02, cutoff=2450.0, gain=0.15, attack=0.14, release=0.38,
                           detune_cents=7.0, kind="warm", seed=1150 + b)
        add(pad_track, pad_hi, t0)
        add(send, pad, t0, 0.16)

        # B1 drums: heavy four-on-floor + 2/4 snare + 16th hats
        for bt in range(4):
            k = kick(dur=0.36, f_hi=124, f_lo=49, tau=0.15, click=0.18, seed=1200 + b * 4 + bt)
            add(b1, k, t0 + bt * beat, 0.44)
        for bt in (1, 3):
            add(b1, snare(dur=0.38, seed=1300 + b * 4 + bt, gated=0.22, body=0.38), t0 + bt * beat, 0.26 * SNARE)
        for s in range(16):
            g = 0.14 if s % 4 == 2 else (0.088 if s % 2 == 0 else 0.055)
            add(b1, hat(dur=0.07, seed=1400 + b * 16 + s, tau=0.018), t0 + s * step16, g,
                pan=0.22 if s % 2 == 0 else -0.22)

        # B1 bass ostinato (16ths)
        for s in range(16):
            f = midi(root + ost[s])
            dur = step16 * 0.92
            n = nsamp(dur)
            tt = np.arange(n) / SR
            env = np.minimum(tt / 0.004, 1.0) * np.exp(-tt / 0.10) * np.minimum((dur - tt) / 0.015, 1.0)
            saw = additive(phase_of(np.full(n, f), SR), "saw", cutoff=760.0, fmax=f, max_harm=22)
            sub = np.sin(TAU * f * tt) * 0.28
            sig = fft_filter((saw * 0.82 + sub) * env, hi=1250.0, order=2)
            add(b1, fade(sig, 0.003, 0.008), t0 + s * step16, 0.26)

        # B1 gate stabs (D minor / Eb / C colors) on beat 1 and 3.5
        for sb, pan in ((0.0, -0.18), (2.5, 0.18)):
            for j, m in enumerate(ch[:3]):
                add_warm_ep(b1, m + 12, t0 + sb * beat, beat * 0.52, 0.15, cutoff=2050.0, pan=pan, tau=0.16)
                add_warm_ep(b1, m + 24, t0 + sb * beat, beat * 0.46, 0.065, cutoff=2700.0, pan=-pan, tau=0.12)

        # Sparse boss motif (low/mid warm lead) every bar: D-Eb-D-C / Bb-A
        if b % 2 == 0:
            motif = [(0.0, "D5", 1.0), (1.0, "Eb5", 0.5), (1.5, "D5", 0.5), (2.0, "C5", 1.7)]
        else:
            motif = [(0.0, "Bb4", 1.0), (1.0, "A4", 1.0), (2.0, "D5", 1.8)]
        for bt, name, d in motif:
            add_lead(b1, note(name), t0 + bt * beat, d * beat * 0.86, 0.118, pan=0.05,
                     cutoff=2500.0, kind_mix=0.45, attack=0.02)

        # B2: driving glass/saw 16th arp + extra brass + string pad + ghost hats/toms
        tones = [m + 12 for m in ch]
        for s in range(16):
            m = tones[arp_pat[s] % len(tones)]
            add_glass(b2, m, t0 + s * step16, 0.100, pan=(-0.28 if s % 2 == 0 else 0.28),
                      dur=0.42, amp_tau=0.09, cutoff=4000.0)
        for sb in (0.0, 2.5):
            for j, m in enumerate(ch[:3]):
                add_warm_ep(b2, m + 12, t0 + sb * beat, beat * 0.42, 0.092, cutoff=2350.0,
                            pan=0.25 if j % 2 else -0.25, tau=0.12)
        str_pad = pad_chord([m + 12 for m in ch[1:3]], bar - 0.05, cutoff=2600.0, gain=0.25,
                            attack=0.18, release=0.4, detune_cents=7.0, kind="saw", seed=1500 + b)
        add(b2, str_pad, t0)
        for s in (3, 7, 11, 15):
            add(b2, hat(dur=0.055, seed=1600 + b * 16 + s, tau=0.015), t0 + s * step16, 0.055,
                pan=0.3 if s % 8 == 3 else -0.3)
        for k, fr in enumerate((165.0, 130.0, 100.0)):
            add(b2, tom(fr, 0.30, seed=1700 + b + k), t0 + (3.25 + 0.25 * k) * beat, 0.19,
                pan=(-0.25 + 0.25 * k))

        # B3: low brass stabs + galloping bass + tension string
        for sb in (0.0, 1.5, 2.5):
            for j, m in enumerate((root, root + 7, root + 12)):
                f = midi(m)
                n = nsamp(beat * 0.5)
                tt = np.arange(n) / SR
                env = np.minimum(tt / 0.006, 1.0) * np.exp(-tt / 0.12) * np.minimum((beat * 0.5 - tt) / 0.02, 1.0)
                saw = additive(phase_of(np.full(n, f), SR), "saw", cutoff=1300.0, fmax=f, max_harm=22)
                add(b3, fade(saw * env, 0.003, 0.01), t0 + sb * beat, 0.16, pan=(-0.15 + 0.15 * j))
            # sub underneath
            n = nsamp(beat * 0.6)
            tt = np.arange(n) / SR
            sub = np.sin(TAU * midi(root - 12) * tt) * np.exp(-tt / 0.16) * np.minimum(tt / 0.01, 1.0)
            add(b3, fade(sub, 0.004, 0.02), t0 + sb * beat, 0.11)
        # galloping 16th bass (softer, higher cutoff than main ostinato)
        for s in range(16):
            off = (0, 7, 12, 7)[s % 4]
            f = midi(root + off)
            dur = step16 * 0.85
            n = nsamp(dur)
            tt = np.arange(n) / SR
            env = np.minimum(tt / 0.004, 1.0) * np.exp(-tt / 0.085) * np.minimum((dur - tt) / 0.015, 1.0)
            saw = additive(phase_of(np.full(n, f), SR), "saw", cutoff=900.0, fmax=f, max_harm=18)
            add(b3, fade(saw * env, 0.003, 0.008), t0 + s * step16, 0.100, pan=0.06 * (-1 if s % 2 else 1))
        # tension string: sustain a high minor-second-ish call (root+24, root+31)
        tsig = pad_chord([ch[2] + 12, ch[2] + 19], bar - 0.04, cutoff=2850.0, gain=0.18,
                         attack=0.2, release=0.35, detune_cents=11.0, kind="saw", seed=1800 + b)
        add(b3, tsig, t0)
        add(tension, tsig, t0, 0.25)

    pad_track *= sc[:, None]
    b1 = b1 + pad_track

    b1 += space(send, 0.38, 222, 2.0)
    b3 += space(tension, 0.38, 222, 2.0)
    loop_bank(bpm, 32, -16.8, {"b1": b1 * 0.96, "b2": b2 * 0.95, "b3": b3 * 0.95})


def render_intermission():
    bpm = 88.0
    beat = 60.0 / bpm
    bar = 4.0 * beat
    step8 = beat / 2.0
    n_bars = 16 + PREROLL
    N = nsamp(n_bars * bar)
    chords = [
        ["Bb2", "D3", "F3", "A3", "C4"],
        ["C3", "E3", "G3", "A3", "D4"],
        ["D3", "F3", "A3", "C4", "E4"],
        ["F3", "A3", "C4", "E4"],
    ]
    roots = [34, 36, 38, 41]

    compile_tr = np.zeros((N, 2))
    port_tr = np.zeros((N, 2))
    send_c = np.zeros((N, 2))
    send_p = np.zeros((N, 2))

    for b in range(n_bars):
        t0 = b * bar
        ch = [note(x) for x in chords[b % 4]]
        root = roots[b % 4]

        # Compile: warm pad + EP arpeggio + soft bass breath
        pad_c = pad_chord([m + 12 for m in ch], bar - 0.04, cutoff=1900.0, gain=0.40, attack=0.38, release=0.85,
                          detune_cents=5.0, kind="warm", seed=2100 + b)
        add(compile_tr, pad_c, t0)
        add(send_c, pad_c, t0, 0.35)
        ep_tones = [m + 12 for m in ch]
        ep_pat = [0, 2, 1, 3, 2, 4, 3, 1]
        for e in range(8):
            m = ep_tones[ep_pat[e] % len(ep_tones)]
            add_ep(compile_tr, m, t0 + e * step8, 0.105, pan=(-0.18 if e % 2 == 0 else 0.18), dur=0.82, amp_tau=0.32)
            add(send_c, fm_tone(midi(m), 0.82, ratio=2.0, index=0.45, index_tau=0.08, attack=0.004, amp_tau=0.30),
                t0 + e * step8, 0.03, pan=(-0.18 if e % 2 == 0 else 0.18))
        # soft bass long tone
        n = nsamp(bar * 0.92)
        tt = np.arange(n) / SR
        env = np.minimum(tt / 0.12, 1.0) * np.exp(-tt / 1.6) * np.minimum((bar * 0.92 - tt) / 0.25, 1.0)
        sub = np.sin(TAU * midi(root) * tt) + 0.25 * np.sin(TAU * midi(root) * 2 * tt)
        add(compile_tr, fade(sub * env, 0.03, 0.08), t0, 0.10)

        # Port: brighter pad + glass arp + gentle pulse
        pad_p = pad_chord([m + 12 for m in ch], bar - 0.04, cutoff=2350.0, gain=0.38, attack=0.25, release=0.7,
                          detune_cents=7.0, kind="warm", seed=2300 + b)
        add(port_tr, pad_p, t0)
        add(send_p, pad_p, t0, 0.32)
        glass_tones = [m + 12 for m in ch[:4]]
        for e in range(16):
            idx = [0, 1, 2, 3, 2, 1, 0, 2, 1, 3, 2, 0, 3, 2, 1, 0][e]
            m = glass_tones[idx % len(glass_tones)] + (12 if e % 8 == 5 else 0)
            add_glass(port_tr, m, t0 + e * (step8 / 2), 0.075 if e % 2 else 0.095,
                      pan=(-0.25 if e % 2 == 0 else 0.25), dur=0.55, amp_tau=0.12, cutoff=4300.0)
            add(send_p, fm_tone(midi(m), 0.55, ratio=2.0, index=0.7, index_tau=0.05, attack=0.003, amp_tau=0.12),
                t0 + e * (step8 / 2), 0.018, pan=(-0.25 if e % 2 == 0 else 0.25))
        # light 8th pulse bass
        for e in range(8):
            f = midi(root + (12 if e in (2, 5) else 0))
            n = nsamp(beat * 0.42)
            tt = np.arange(n) / SR
            env = np.minimum(tt / 0.01, 1.0) * np.exp(-tt / 0.22) * np.minimum((beat * 0.42 - tt) / 0.03, 1.0)
            sig = additive(phase_of(np.full(n, f), SR), "tri", cutoff=900.0, fmax=f, max_harm=10) * env
            add(port_tr, fade(sig, 0.004, 0.01), t0 + e * step8, 0.11)

    compile_tr += space(send_c, 0.58, 240, 2.0)
    port_tr += space(send_p, 0.42, 241, 1.8)
    loop_bank(bpm, 16, -20.5, {"compile": compile_tr, "port": port_tr})


def render_overclock(bpm, chords, name):
    # B mix: brighter upper octave, no second sub and only a trace of pad.
    beat = 60.0 / bpm
    bar = beat * 4
    step16 = beat / 4
    n_bars = 32 + PREROLL
    N = nsamp(n_bars * bar)
    track = np.zeros((N, 2))
    pad_track = np.zeros_like(track)
    send = np.zeros_like(track)
    arp_pat = [0, 1, 2, 3, 4, 3, 2, 1, 0, 2, 1, 3, 2, 4, 3, 2]
    for b in range(n_bars):
        t0 = b * bar
        ch = [note(x) for x in chords[b % 4]]
        # bright pad
        pad = pad_chord([m + 12 for m in ch[:4]], bar - 0.02, cutoff=2850.0, gain=0.06, attack=0.04, release=0.2,
                        detune_cents=7.0, kind="warm", seed=2500 + b)
        add(pad_track, pad, t0)
        tones = [m + 12 for m in ch[:4]]
        # gated glass+saw arp
        for s in range(16):
            m = tones[arp_pat[s] % len(tones)] + 12
            f = midi(m)
            dur = step16 * 0.82
            n = nsamp(dur)
            tt = np.arange(n) / SR
            env = np.minimum(tt / 0.004, 1.0) * np.exp(-tt / 0.11) * np.minimum((dur - tt) / 0.015, 1.0)
            glass = np.sin(TAU * f * tt) + 0.3 * np.sin(TAU * 2 * f * tt) * np.exp(-tt / 0.05)
            saw = additive(phase_of(np.full(n, f), SR), "saw", cutoff=3400.0, fmax=f, max_harm=20) * 0.25
            sig = fft_filter((glass * 0.7 + saw) * env, hi=4200.0, order=2)
            add(track, fade(sig, 0.002, 0.01), t0 + s * step16, 0.105, pan=(-0.3 if s % 2 == 0 else 0.3))
        # soft hat 8ths
        for e in range(8):
            add(track, hat(0.07, seed=2600 + b * 8 + e, tau=0.02), t0 + e * step16 * 2, 0.055,
                pan=0.25 if e % 2 else -0.25)

        add(send, pad, t0, 0.20)
    track += pad_track * sidechain_env(N, bpm, depth=0.35, tau=0.10)[:, None]
    track += space(send, 0.35, 270, 1.4)
    loop_bank(bpm, 32, -18.5, {name: track})


def render_transition():
    # An independent cue, not behind a closed Surge/B3 fader.
    t = np.arange(nsamp(0.85)) / SR
    air = noise_sweep(0.85, 330, 2400, q=1.4, seed=911)
    air *= (t / 0.85)**2 * np.minimum((0.85 - t) / 0.08, 1.0)
    pcm = np.stack([air, air], axis=1)
    encode("sweep", level_to_rms(fade(pcm, 0.02, 0.04), -23.0), round(0.85 * RATE))


def render_victory():
    N = nsamp(3.5)
    dry = np.zeros((N, 2))
    send = np.zeros((N, 2))
    # warm stable pad (D major add9)
    pad = pad_chord([note(x) for x in ["D3", "A3", "F#4", "A4", "E5"]], 1.8, cutoff=2200.0, gain=0.52,
                    attack=0.05, release=1.4, detune_cents=6.0, kind="warm", seed=2800)
    add(dry, pad, 0.0)
    add(send, pad, 0.0, 0.35)
    # sub bloom
    tt = np.arange(nsamp(1.6)) / SR
    env = np.minimum(tt / 0.01, 1.0) * np.exp(-tt / 0.45)
    sub = np.sin(phase_of(73.42 * (0.55 + 0.45 * np.exp(-tt / 0.06)), SR)) * env
    add(dry, fade(sub, 0.004, 0.1), 0.0, 0.38)
    # rising motif D-F#-A-C#-D with warm saw + glass
    seq = [("D5", 0.00, 0.55), ("F#5", 0.11, 0.55), ("A5", 0.22, 0.58), ("C#6", 0.33, 0.62), ("D6", 0.46, 1.4)]
    for i, (nm, st, d) in enumerate(seq):
        m = note(nm)
        add_lead(dry, m, st, d, 0.13, pan=(-0.15 if i % 2 == 0 else 0.15), cutoff=2500.0,
                 vibrato=False, kind_mix=0.42, attack=0.01, release=0.25)
        add_glass(dry, m + 12, st + 0.015, 0.080, pan=(0.28 if i % 2 == 0 else -0.28), dur=1.3, amp_tau=0.45, cutoff=4000.0)
        # send copies
        f = midi(m)
        sig = fm_tone(f, 1.0, ratio=2.0, index=0.5, index_tau=0.1, attack=0.01, amp_tau=0.38)
        add(send, sig, st, 0.10)
    # clean release
    wet = reverb(send, decay=2.2, mix=1.0, predelay=0.02, seed=281, hi=3600.0, stereo_out=True)
    m = min(N, len(wet))
    dry[:m] += wet[:m] * 0.6
    out = fade(dry, 0.01, 0.6)
    out = tone_shape(out, shelf_fc=1800.0, shelf_db=2.5)
    out = level_to_rms(out, -17.5, -1.0)
    encode("victory", out, round(N * RATE / SR), 2)

def render_defeat():
    N = nsamp(3.1)
    dry = np.zeros((N, 2))
    send = np.zeros((N, 2))
    notes = [("D4", 0.0, 1.1), ("C4", 0.46, 1.1), ("Bb3", 0.92, 1.1), ("A3", 1.38, 1.7)]
    for i, (nm, st, d) in enumerate(notes):
        m = note(nm)
        fbase = midi(m)
        n = nsamp(d + 0.4)
        tt = np.arange(n) / SR
        # tape-stop pitch sag, stronger for later notes
        sag = 1.0 - (0.018 + 0.010 * i) * (tt / max(d, 0.1)) ** 1.8
        phase = phase_of(fbase * sag, SR)
        env = np.minimum(tt / 0.02, 1.0) * np.exp(-tt / 0.75) * np.minimum((d + 0.4 - tt) / 0.28, 1.0)
        sig = additive(phase, "warm", cutoff=1300.0 - 120 * i, fmax=fbase, max_harm=20) * env
        sig += 0.22 * np.sin(phase) * env
        add(dry, fade(sig, 0.005, 0.05), st, 0.24, pan=(-0.16 if i % 2 == 0 else 0.16))
        add(send, fade(sig, 0.005, 0.05), st, 0.13)
    # Low sub fall + closing air
    tt = np.arange(nsamp(2.2)) / SR
    f = 82.0 * np.exp(-tt / 1.1) + 34.0
    sub = np.sin(phase_of(f, SR)) * np.minimum(tt / 0.02, 1.0) * np.exp(-tt / 0.8)
    add(dry, fade(sub, 0.005, 0.2), 0.15, 0.34)
    air = noise_sweep(2.0, 1200.0, 180.0, q=1.2, seed=3001)
    tt2 = np.arange(len(air)) / SR
    air = air * (1.0 - tt2 / 2.0) ** 2 * np.minimum(tt2 / 0.1, 1.0)
    add(dry, fade(air, 0.02, 0.3), 0.3, 0.085)
    wet = reverb(send, decay=2.4, mix=1.0, predelay=0.02, seed=301, hi=2600.0, stereo_out=True)
    m = min(N, len(wet))
    dry[:m] += wet[:m] * 0.6
    out = fade(dry, 0.02, 0.6)
    out = tone_shape(out, cut_fc=300.0, cut_db=-1.5, cut_q=0.8, shelf_fc=1800.0, shelf_db=1.5)
    out = level_to_rms(out, -17.0, -1.0)
    encode("defeat", out, round(N * RATE / SR), 2)


if __name__ == "__main__":
    jobs = {"menu": render_menu, "combat": render_combat, "boss": render_boss,
            "bay": render_intermission, "boost": lambda: render_overclock(110, COMBAT, "boost"),
            "boss_boost": lambda: render_overclock(132, BOSS, "boss_boost"),
            "sweep": render_transition, "victory": render_victory, "defeat": render_defeat}
    cli = argparse.ArgumentParser()
    cli.add_argument("--ffmpeg", default="ffmpeg")
    cli.add_argument("--only", nargs="+", choices=list(jobs))
    args = cli.parse_args()
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for job in args.only or jobs:
        jobs[job]()
