"""SOFT-KERNEL SYNTHWAVE. Offline DSP from the supplied audio_kit.py."""
from __future__ import annotations
import math
import numpy as np

SR = 48000
TAU = 2.0 * np.pi


# ----------------------------------------------------------------------------
# Basic helpers
# ----------------------------------------------------------------------------

def db(v: float) -> float:
    return 10.0 ** (v / 20.0)


def midi(note) -> float:
    """MIDI note number -> Hz (A4=69=440Hz)."""
    return 440.0 * (2.0 ** ((float(note) - 69.0) / 12.0))


_NOTE_PC = {
    "C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5,
    "F#": 6, "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11,
}


def note(name: str) -> float:
    """Scientific pitch name -> MIDI note number (C4 = 60)."""
    s = name.strip()
    pc = s[0].upper()
    rest = s[1:]
    if rest.startswith("#") or rest.startswith("b"):
        pc += rest[0]
        rest = rest[1:]
    return float(12 * (int(rest) + 1) + _NOTE_PC[pc])


def hz(name: str) -> float:
    return midi(note(name))


def nsamp(dur: float, sr: int = SR) -> int:
    return max(1, int(round(dur * sr)))


def taxis(dur: float, sr: int = SR) -> np.ndarray:
    return np.arange(nsamp(dur, sr), dtype=np.float64) / sr


def smoothstep(x):
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3.0 - 2.0 * x)


def fade(sig: np.ndarray, fin: float = 0.002, fout: float = 0.012, sr: int = SR) -> np.ndarray:
    """In-place-safe cosine fades to prevent clicks."""
    out = np.array(sig, dtype=np.float64, copy=True)
    n = out.shape[0]
    ni = min(nsamp(fin, sr) if fin > 0 else 0, n // 2)
    no = min(nsamp(fout, sr) if fout > 0 else 0, n // 2)
    if ni > 0:
        ramp = 0.5 - 0.5 * np.cos(np.linspace(0.0, np.pi, ni))
        if out.ndim == 2:
            out[:ni] *= ramp[:, None]
        else:
            out[:ni] *= ramp
    if no > 0:
        ramp = 0.5 + 0.5 * np.cos(np.linspace(0.0, np.pi, no))
        if out.ndim == 2:
            out[-no:] *= ramp[:, None]
        else:
            out[-no:] *= ramp
    return out


def pan_gains(pan: float) -> tuple[float, float]:
    """Linear balance pan: center = (1,1), hard left = (1,0)."""
    pan = float(np.clip(pan, -1.0, 1.0))
    return min(1.0, 1.0 - pan), min(1.0, 1.0 + pan)


def stereo(mono: np.ndarray, pan: float = 0.0) -> np.ndarray:
    gl, gr = pan_gains(pan)
    return np.stack([mono * gl, mono * gr], axis=1)


def add(buf: np.ndarray, sig: np.ndarray, start: float = 0.0, gain: float = 1.0,
        pan: float = 0.0, sr: int = SR) -> None:
    """Mix sig into buf (mono or stereo) at time start (seconds)."""
    if sig is None or len(sig) == 0:
        return
    s = int(round(start * sr))
    if s < 0:
        sig = sig[-s:]
        s = 0
    n = buf.shape[0]
    if s >= n:
        return
    m = min(n - s, sig.shape[0])
    if m <= 0:
        return
    chunk = sig[:m] * gain
    if buf.ndim == 2:
        if chunk.ndim == 1:
            gl, gr = pan_gains(pan)
            buf[s:s + m, 0] += chunk * gl
            buf[s:s + m, 1] += chunk * gr
        else:
            gl, gr = pan_gains(pan)
            buf[s:s + m, 0] += chunk[:, 0] * gl
            buf[s:s + m, 1] += chunk[:, 1] * gr
    else:
        if chunk.ndim == 2:
            buf[s:s + m] += chunk.mean(axis=1)
        else:
            buf[s:s + m] += chunk


def rms_db(x: np.ndarray) -> float:
    y = np.asarray(x, dtype=np.float64)
    v = float(np.sqrt(np.mean(y * y)) + 1e-15)
    return 20.0 * math.log10(v)


def peak_db(x: np.ndarray) -> float:
    v = float(np.max(np.abs(x))) + 1e-15
    return 20.0 * math.log10(v)


def soft_clip(x: np.ndarray, drive: float = 1.0) -> np.ndarray:
    """Smooth saturation, unity-ish small-signal gain."""
    if drive <= 0:
        return x
    return np.tanh(x * drive) / math.tanh(drive)

def level_to_rms(x: np.ndarray, target_rms_db: float, peak_limit_db: float = -1.0) -> np.ndarray:
    """Raise/lower overall gain toward an RMS target without letting peak exceed the limit."""
    out = np.asarray(x, dtype=np.float64).copy()
    cur_rms = rms_db(out)
    g = db(target_rms_db - cur_rms)
    peak_after = peak_db(out) + 20.0 * math.log10(max(g, 1e-9))
    if peak_after > peak_limit_db:
        g = db(peak_limit_db - peak_db(out))
    return out * g

def fft_filter(x: np.ndarray, lo: float | None = None, hi: float | None = None,
               order: int = 2, sr: int = SR) -> np.ndarray:
    """Zero-phase Butterworth-magnitude filter via FFT. Works on mono/stereo."""
    a = np.asarray(x, dtype=np.float64)
    if a.ndim == 2:
        return np.stack([fft_filter(a[:, c], lo, hi, order, sr) for c in range(a.shape[1])], axis=1)
    n = len(a)
    if n < 8:
        return a
    spec = np.fft.rfft(a)
    freqs = np.fft.rfftfreq(n, 1.0 / sr)
    h = np.ones_like(freqs)
    if hi is not None and hi > 0:
        h *= 1.0 / np.sqrt(1.0 + (freqs / hi) ** (2 * order))
    if lo is not None and lo > 0:
        r = np.maximum(freqs / lo, 1e-9)
        h *= 1.0 / np.sqrt(1.0 + r ** (-2 * order))
    return np.fft.irfft(spec * h, n=n)


def tone_shape(x: np.ndarray, cut_fc: float = 320.0, cut_db: float = 0.0, cut_q: float = 0.8,
               shelf_fc: float = 1600.0, shelf_db: float = 0.0, sr: int = SR) -> np.ndarray:
    """Mastering-style zero-phase EQ: one broad low-mid bell + gentle high shelf."""
    a = np.asarray(x, dtype=np.float64)
    if a.ndim == 2:
        return np.stack([tone_shape(a[:, c], cut_fc, cut_db, cut_q, shelf_fc, shelf_db, sr) for c in range(a.shape[1])], axis=1)
    n = len(a)
    if n < 8:
        return a
    spec = np.fft.rfft(a)
    f = np.fft.rfftfreq(n, 1.0 / sr)
    h = np.ones_like(f)
    if abs(cut_db) > 1e-6:
        g = 10.0 ** (cut_db / 20.0)
        r = (f * f - cut_fc * cut_fc) / np.maximum(f * cut_fc / cut_q, 1e-6)
        bell = 1.0 / (1.0 + r * r)
        h *= 1.0 + (g - 1.0) * bell
    if abs(shelf_db) > 1e-6:
        g2 = 10.0 ** (shelf_db / 20.0)
        r2 = (f / shelf_fc) ** 2
        shelf = r2 / (1.0 + r2)
        h *= 1.0 + (g2 - 1.0) * shelf
    return np.fft.irfft(spec * h, n=n)


def convolve_fft(x: np.ndarray, ir: np.ndarray) -> np.ndarray:
    a = np.asarray(x, dtype=np.float64)
    b = np.asarray(ir, dtype=np.float64)
    if a.ndim == 2:
        return np.stack([convolve_fft(a[:, c], b) for c in range(a.shape[1])], axis=1)
    n = len(a) + len(b) - 1
    nfft = 1 << (n - 1).bit_length()
    y = np.fft.irfft(np.fft.rfft(a, nfft) * np.fft.rfft(b, nfft), nfft)[:n]
    return y


def reverb(sig: np.ndarray, decay: float = 0.8, mix: float = 0.18, predelay: float = 0.012,
           seed: int = 7, hi: float = 4800.0, lo: float = 180.0, sr: int = SR,
           stereo_out: bool = False) -> np.ndarray:
    """Convolution reverb with a noise-decay IR. Returns padded signal."""
    a = np.asarray(sig, dtype=np.float64)
    n_ir = nsamp(max(decay * 1.6, 0.05), sr)
    tt = np.arange(n_ir) / sr
    rng = np.random.default_rng(seed)

    def make_ir(sd):
        r = np.random.default_rng(sd)
        ir = r.standard_normal(n_ir) * np.exp(-tt / (decay / 4.0 + 1e-4))
        ir[:nsamp(0.004, sr)] *= np.linspace(0.0, 1.0, nsamp(0.004, sr))
        ir = fft_filter(ir, lo=lo, hi=hi, order=1, sr=sr)
        ir /= np.sqrt(np.sum(ir * ir)) + 1e-12
        return ir

    pre = nsamp(predelay, sr)
    if a.ndim == 2 or stereo_out:
        if a.ndim == 1:
            a2 = np.stack([a, a], axis=1)
        else:
            a2 = a
        outs = []
        for c in range(2):
            wet = convolve_fft(a2[:, c], make_ir(seed + 13 * c + 1))
            dry = np.zeros(wet.shape[0])
            dry[:a2.shape[0]] = a2[:, c]
            full = np.zeros(len(wet) + pre, dtype=np.float64)
            full[:len(dry)] += dry * (1.0 - mix)
            full[pre:pre + len(wet)] += wet * mix
            outs.append(full)
        return np.stack(outs, axis=1)
    wet = convolve_fft(a, make_ir(seed))
    out = np.zeros(wet.shape[0] + pre)
    out[:len(a)] += a * (1.0 - mix)
    out[pre:pre + len(wet)] += wet * mix
    return out


# ----------------------------------------------------------------------------
# Noise / sweeps
# ----------------------------------------------------------------------------

def band_noise(dur: float, lo: float, hi: float, seed: int = 0, order: int = 2,
               sr: int = SR) -> np.ndarray:
    n = nsamp(dur, sr)
    rng = np.random.default_rng(seed)
    x = rng.standard_normal(n)
    x = fft_filter(x, lo=lo, hi=hi, order=order, sr=sr)
    return x / (np.sqrt(np.mean(x * x)) + 1e-12)


def noise_sweep(dur: float, f0: float, f1: float, q: float = 1.6, seed: int = 1,
                sr: int = SR, order: int = 2) -> np.ndarray:
    """Crossfade between two band-limited noise colors to suggest a sweep."""
    n = nsamp(dur, sr)
    tt = np.arange(n) / sr / max(dur, 1e-6)
    w = smoothstep(tt)
    a = band_noise(dur, max(20.0, f0 / math.sqrt(q)), min(sr * 0.45, f0 * math.sqrt(q)), seed + 1, order, sr)
    b = band_noise(dur, max(20.0, f1 / math.sqrt(q)), min(sr * 0.45, f1 * math.sqrt(q)), seed + 2, order, sr)
    return a * np.sqrt(1.0 - w) + b * np.sqrt(w)


def burst_noise(dur: float, lo: float, hi: float, seed: int, tau: float,
                attack: float = 0.002, sr: int = SR) -> np.ndarray:
    n = nsamp(dur, sr)
    tt = np.arange(n) / sr
    env = np.minimum(tt / max(attack, 1e-5), 1.0) * np.exp(-tt / max(tau, 1e-4))
    return band_noise(dur, lo, hi, seed, 2, sr) * env


# ----------------------------------------------------------------------------
# Oscillators (band-limited additive for saw/square/triangle)
# ----------------------------------------------------------------------------

def freq_curve(f0: float, f1: float, dur: float, curve: str = "exp", sr: int = SR) -> np.ndarray:
    n = nsamp(dur, sr)
    if curve == "exp" and f0 > 0 and f1 > 0:
        return f0 * (f1 / f0) ** (np.arange(n) / max(n - 1, 1))
    return np.linspace(f0, f1, n)


def phase_of(freq, sr: int = SR) -> np.ndarray:
    f = np.asarray(freq, dtype=np.float64)
    if f.ndim == 0:
        f = np.atleast_1d(f)
    return TAU * np.cumsum(f) / sr


def additive(phase: np.ndarray, kind: str = "saw", cutoff: float | None = None,
             fmax: float | None = None, max_harm: int = 32) -> np.ndarray:
    """Band-limited harmonic oscillator from a phase array."""
    if kind == "sine":
        return np.sin(phase)
    if fmax is None or fmax <= 0:
        fmax = 440.0
    if cutoff is None:
        k_max = max_harm
    else:
        k_max = max(1, min(max_harm, int(cutoff / max(fmax, 1.0))))
    out = np.zeros_like(phase, dtype=np.float64)
    if kind == "saw":
        for k in range(1, k_max + 1):
            out += np.sin(k * phase) / k
        return out * (2.0 / math.pi)
    if kind == "square":
        for k in range(1, k_max + 1, 2):
            out += np.sin(k * phase) / k
        return out * (4.0 / math.pi)
    if kind == "tri":
        sign = 1.0
        for k in range(1, k_max + 1, 2):
            out += sign * np.sin(k * phase) / (k * k)
            sign = -sign
        return out * (8.0 / (math.pi ** 2))
    if kind == "pulse25":
        # 25% pulse = 0.5 * (saw(phi) + saw(phi + pi/2))? Use difference of two saws.
        half = math.pi * 0.5
        for k in range(1, k_max + 1):
            out += (np.sin(k * phase) - np.sin(k * (phase + half))) / k
        return out * (2.0 / math.pi)
    if kind == "warm":
        # Soft saw: steeper 1/k^1.35 rolloff, good for pads.
        for k in range(1, k_max + 1):
            out += np.sin(k * phase) / (k ** 1.35)
        return out * 0.92
    if kind == "organ":
        for k, a in ((1, 1.0), (2, 0.35), (3, 0.18), (4, 0.08)):
            if k <= k_max:
                out += a * np.sin(k * phase)
        return out * 0.62
    raise ValueError(f"unknown oscillator kind: {kind}")


def osc_const(freq: float, dur: float, kind: str = "saw", cutoff: float | None = None,
              max_harm: int = 32, sr: int = SR) -> np.ndarray:
    n = nsamp(dur, sr)
    phase = TAU * freq * np.arange(n) / sr
    return additive(phase, kind, cutoff, freq, max_harm)

def fm_tone(freq: float | np.ndarray, dur: float, ratio: float = 2.0, index: float | np.ndarray = 1.0,
            index_tau: float = 0.08, attack: float = 0.003, amp_tau: float = 0.2,
            sr: int = SR) -> np.ndarray:
    n = nsamp(dur, sr)
    tt = np.arange(n) / sr
    if np.isscalar(freq):
        ph = TAU * freq * tt
    else:
        ph = phase_of(np.asarray(freq)[:n], sr)
    if np.isscalar(index):
        idx = index * np.exp(-tt / max(index_tau, 1e-4))
    else:
        idx = np.asarray(index)[:n]
    mod = np.sin(ph * ratio)
    sig = np.sin(ph + idx * mod)
    env = np.minimum(tt / max(attack, 1e-5), 1.0) * np.exp(-tt / max(amp_tau, 1e-4))
    return sig * env

def pad_chord(notes_midi: list[float], dur: float, cutoff: float = 1800.0, gain: float = 1.0,
              attack: float = 0.35, release: float = 0.9, detune_cents: float = 7.0,
              kind: str = "warm", seed: int = 3, sr: int = SR) -> np.ndarray:
    """Lush stereo pad for one chord, including release tail. Returns (n, 2)."""
    total = dur + release
    n = nsamp(total, sr)
    out = np.zeros((n, 2), dtype=np.float64)
    rng = np.random.default_rng(seed)
    env = np.ones(n)
    na = min(nsamp(attack, sr), n)
    nr = min(nsamp(release, sr), n)
    env[:na] = 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, na))
    env[-nr:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, nr))
    for j, m in enumerate(notes_midi):
        f0 = midi(m)
        for side, cents in ((-1, -detune_cents), (1, detune_cents)):
            f = f0 * 2 ** (cents / 1200.0)
            # small drift LFO
            drift = 1.0 + 0.0012 * np.sin(TAU * (0.11 + 0.03 * j) * np.arange(n) / sr + rng.random() * TAU)
            ph = phase_of(f * drift, sr)
            sig = additive(ph, kind, cutoff=cutoff * (1.08 if side > 0 else 0.96), fmax=float(np.max(f)), max_harm=28)
            w = 0.5 + 0.12 * j
            if side < 0:
                out[:, 0] += sig * env * gain * w
                out[:, 1] += sig * env * gain * w * 0.36
            else:
                out[:, 1] += sig * env * gain * w
                out[:, 0] += sig * env * gain * w * 0.36
    return out / max(len(notes_midi), 1) * 1.55


# ----------------------------------------------------------------------------
# Drums (music / impact building blocks)
# ----------------------------------------------------------------------------

def kick(dur: float = 0.36, f_hi: float = 118.0, f_lo: float = 46.0, tau: float = 0.15,
         click: float = 0.18, seed: int = 1, sr: int = SR) -> np.ndarray:
    n = nsamp(dur, sr)
    tt = np.arange(n) / sr
    # Pitch drop settles in ~30 ms.
    f = f_lo + (f_hi - f_lo) * np.exp(-tt / 0.026)
    ph = phase_of(f, sr)
    body = np.sin(ph) * np.exp(-tt / tau)
    body *= np.minimum(tt / 0.002, 1.0)
    ck = burst_noise(dur, 700.0, 2600.0, seed, 0.008, 0.001, sr) * click
    return fade(body * 0.95 + ck, 0.0, 0.03, sr)


def snare(dur: float = 0.42, seed: int = 2, gated: float = 0.26, body: float = 0.38, sr: int = SR) -> np.ndarray:
    n = nsamp(dur, sr)
    tt = np.arange(n) / sr
    # body
    fb = 165.0 + 55.0 * np.exp(-tt / 0.025)
    b = np.sin(phase_of(fb, sr)) * np.exp(-tt / 0.075) * body
    # noise: crack + gated tail
    nz = band_noise(dur, 850.0, 3600.0, seed, 2, sr)
    crack = np.exp(-tt / 0.075)
    gate = np.where(tt < gated, 1.0, np.exp(-(tt - gated) / 0.018)) * np.exp(-tt / 0.20)
    env = 0.62 * crack + 0.38 * gate
    sig = nz * env * 0.85 + b
    sig *= np.minimum(tt / 0.0015, 1.0)
    return fade(sig, 0.0, 0.03, sr)


def hat(dur: float = 0.09, seed: int = 3, bright: float = 1.0, tau: float = 0.024, sr: int = SR) -> np.ndarray:
    n = nsamp(dur, sr)
    tt = np.arange(n) / sr
    # Soft highs: band 4.2-9 kHz, short decay.
    nz = band_noise(dur, 4200.0, 8200.0, seed, 2, sr)
    nz = fft_filter(nz, hi=7800.0 + 700.0 * bright, order=2, sr=sr)
    env = np.minimum(tt / 0.001, 1.0) * np.exp(-tt / tau)
    return fade(nz * env * 0.55, 0.0, 0.012, sr)


def tom(freq: float = 150.0, dur: float = 0.34, seed: int = 5, sr: int = SR) -> np.ndarray:
    n = nsamp(dur, sr)
    tt = np.arange(n) / sr
    f = freq * (1.0 + 0.55 * np.exp(-tt / 0.035))
    body = np.sin(phase_of(f, sr)) * np.exp(-tt / 0.11) * np.minimum(tt / 0.002, 1.0)
    ck = burst_noise(dur, 250.0, 1200.0, seed, 0.03, 0.001, sr) * 0.18
    return fade(body + ck, 0.0, 0.025, sr)


def sidechain_env(n: int, bpm: float, depth: float = 0.35, tau: float = 0.12, sr: int = SR,
                  every: int = 1) -> np.ndarray:
    """Periodic ducking envelope locked to beats (period = 60/bpm*every)."""
    tt = np.arange(n) / sr
    beat = 60.0 / bpm * every
    ph = np.mod(tt, beat)
    duck = np.exp(-ph / max(tau, 1e-3)) * np.minimum(ph / 0.008, 1.0)
    return 1.0 - depth * duck
