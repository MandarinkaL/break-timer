#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Синтез звука «бой колокола» для таймера перерыва.

Колокол — это набор негармонических частичных тонов (гул, основной, терция,
квинта, номинал и выше), каждая со своей громкостью и скоростью затухания.
Плюс короткий шумовой удар в начале.

Запуск:  python3 make_bell.py ../resources/bell.wav
"""
import sys
import wave
import struct

import numpy as np

SR = 44100
DUR = 3.4  # длина одного удара, секунды


def bell(f0=196.0, dur=DUR, sr=SR, seed=1):
    t = np.arange(int(sr * dur)) / sr
    out = np.zeros_like(t)

    # (отношение к основному тону, амплитуда, время полузатухания)
    partials = [
        (0.500, 0.55, 3.2),   # гул
        (1.000, 0.70, 3.0),   # основной
        (1.183, 0.45, 1.9),   # терция — «колокольный» привкус
        (1.506, 0.30, 1.5),   # квинта
        (2.000, 0.55, 1.2),   # номинал
        (2.514, 0.28, 0.85),
        (2.662, 0.22, 0.80),
        (3.011, 0.18, 0.70),
        (4.166, 0.12, 0.55),
        (5.433, 0.08, 0.40),
    ]
    for ratio, amp, tau in partials:
        f = f0 * ratio
        # лёгкое биение — два близких тона, как у настоящего колокола
        detune = 1.0 + 0.0012 * np.sin(ratio * 7.0)
        env = np.exp(-t / tau)
        out += amp * env * (0.6 * np.sin(2 * np.pi * f * t)
                            + 0.4 * np.sin(2 * np.pi * f * detune * t + 0.7))

    # удар молота: короткий шум, быстро гаснущий
    rng = np.random.default_rng(seed)
    noise = rng.normal(0, 1, len(t))
    noise *= np.exp(-t / 0.012)
    b = np.cumsum(noise)
    b = np.convolve(b, np.ones(8) / 8, mode="same")
    b /= max(abs(b).max(), 1e-9)
    out += 0.35 * b

    # плавное появление (3 мс) и плавное затухание в конце
    fade_in = int(0.003 * sr)
    out[:fade_in] *= np.linspace(0, 1, fade_in)
    tail = int(0.25 * sr)
    out[-tail:] *= np.linspace(1, 0, tail)

    out /= max(abs(out).max(), 1e-9)
    out *= 0.92
    return out


def write_wav(path, samples, sr=SR):
    pcm = (np.clip(samples, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(sr)
        f.writeframes(pcm.tobytes())


if __name__ == "__main__":
    dst = sys.argv[1] if len(sys.argv) > 1 else "bell.wav"
    y = bell()
    write_wav(dst, y)
    print(f"готово: {dst}  {len(y)/SR:.2f} с, {len(y)*2} байт")
