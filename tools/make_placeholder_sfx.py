# -*- coding: utf-8 -*-
"""仮の効果音を合成して assets/sfx/ に書き出す。

外部の素材を使わず、Python の標準ライブラリだけで波形を計算して WAV(22.05 kHz / モノラル / 16 bit)にする。
本番の音を見つけたら、同じ名前のファイルで上書きすれば差し替わる(scripts/sfx.gd を参照)。

使い方(プロジェクトのフォルダで):
    python tools/make_placeholder_sfx.py

乱数は固定のシードなので、何度実行しても同じ音になる。
"""
import math
import os
import random
import struct
import sys
import wave

RATE = 22050
TAU = 2.0 * math.pi


def n_samples(sec):
    return int(round(sec * RATE))


def write_wav(path, samples, peak=0.9):
    """最大振幅が peak になるよう正規化して 16 bit の WAV に書く。"""
    top = max(abs(s) for s in samples) or 1.0
    scale = peak / top
    frames = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s * scale)) * 32767)) for s in samples)
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(frames)


def resonator(signal, freq, q, passes=1):
    """2 極の共振フィルタ(その周波数だけを強める)。passes=2 にすると、同じ信号を 2 周流して
    2 周目だけを使うので、フィルタの状態が落ち着いた継ぎ目のないループになる。"""
    w = TAU * freq / RATE
    r = math.exp(-w / (2.0 * q))
    a1 = 2.0 * r * math.cos(w)
    a2 = -r * r
    gain = 1.0 - r
    y1 = y2 = 0.0
    out = []
    for p in range(passes):
        out = []
        for x in signal:
            y = gain * x + a1 * y1 + a2 * y2
            y2, y1 = y1, y
            out.append(y)
    return out


def noise(count, rng):
    return [rng.uniform(-1.0, 1.0) for _ in range(count)]


def decay(i, sec):
    """i サンプル目の減衰(sec 秒で約 1/1000 になる)。"""
    return math.exp(-6.9 * i / (sec * RATE))


def attack(i, sec=0.004):
    """鳴り始めのプチ音を防ぐ短い立ち上がり。"""
    return min(1.0, i / (sec * RATE))


def tones(count, parts, length_sec):
    """減衰する正弦波の重ね合わせ。parts = [(周波数, 音量, 減衰秒), ...]"""
    out = []
    for i in range(count):
        t = i / RATE
        v = 0.0
        for freq, amp, dec in parts:
            v += amp * math.sin(TAU * freq * t) * decay(i, dec)
        out.append(v * attack(i))
    return out


def make_cut_loop(rng):
    """金属を削る音: 雑音を高い帯域で共振させ、細かく震わせる。2 秒で継ぎ目なく繰り返せる。"""
    count = n_samples(2.0)
    src = noise(count, rng)
    a = resonator(src, 1850.0, 9.0, passes=2)
    b = resonator(src, 3300.0, 12.0, passes=2)
    c = resonator(src, 5200.0, 8.0, passes=2)
    out = []
    for i in range(count):
        t = i / RATE
        flutter = 1.0 + 0.28 * math.sin(TAU * 23.0 * t) + 0.12 * math.sin(TAU * 61.0 * t)
        whine = 0.05 * math.sin(TAU * 1240.0 * t + 1.5 * math.sin(TAU * 7.0 * t))
        out.append((a[i] * 1.0 + b[i] * 0.8 + c[i] * 0.45) * flutter + whine)
    return out


def make_motor_loop(rng):
    """旋盤のモーター: 低いうなり。周波数は全て 0.5 Hz の倍数なので 2 秒で継ぎ目なく繰り返せる。"""
    count = n_samples(2.0)
    hiss = resonator(noise(count, rng), 420.0, 2.0, passes=2)
    out = []
    for i in range(count):
        t = i / RATE
        v = (0.6 * math.sin(TAU * 58.0 * t) + 0.35 * math.sin(TAU * 116.0 * t + 0.4)
             + 0.2 * math.sin(TAU * 174.0 * t + 1.1) + 0.1 * math.sin(TAU * 290.0 * t))
        v *= 1.0 + 0.08 * math.sin(TAU * 4.0 * t)
        out.append(v + 0.5 * hiss[i])
    return out


def make_shave(rng):
    """後工程の削り 1 打: 短い擦過音。"""
    count = n_samples(0.11)
    src = noise(count, rng)
    a = resonator(src, 2600.0, 5.0)
    b = resonator(src, 4300.0, 6.0)
    return [(a[i] + 0.7 * b[i]) * decay(i, 0.10) * attack(i, 0.002) for i in range(count)]


def make_weld(rng):
    """肉盛り溶接 1 打: 低いうなりの上にパチパチした放電。"""
    count = n_samples(0.38)
    crackle = []
    level = 0.0
    for i in range(count):
        if rng.random() < 0.035:
            level = rng.uniform(0.5, 1.0)
        level *= 0.93
        crackle.append(rng.uniform(-1.0, 1.0) * level)
    bright = resonator(crackle, 3600.0, 2.0)
    out = []
    for i in range(count):
        t = i / RATE
        buzz = 0.5 if math.sin(TAU * 100.0 * t) > 0.0 else -0.5
        env = attack(i, 0.006) * decay(i, 0.42)
        out.append((0.55 * buzz * (0.6 + 0.4 * math.sin(TAU * 37.0 * t)) + 2.2 * bright[i] + 0.8 * crackle[i]) * env)
    return out


def make_sweep(count, f0, f1, dec, rng=None, noise_amount=0.0):
    """周波数が f0 から f1 へ動く音。"""
    out = []
    phase = 0.0
    for i in range(count):
        k = i / max(1, count - 1)
        freq = f0 + (f1 - f0) * k
        phase += TAU * freq / RATE
        v = math.sin(phase)
        if rng is not None:
            v += noise_amount * rng.uniform(-1.0, 1.0)
        out.append(v * decay(i, dec) * attack(i))
    return out


def make_horn(sec, base, blasts):
    """工場の合図のホーン。blasts = [(開始秒, 長さ秒), ...]"""
    count = n_samples(sec)
    out = [0.0] * count
    for start, length in blasts:
        first = n_samples(start)
        for j in range(n_samples(length)):
            i = first + j
            if i >= count:
                break
            t = j / RATE
            v = 0.0
            for freq in (base, base * 1.26, base * 1.5):
                saw = 2.0 * ((freq * t) % 1.0) - 1.0
                v += saw
            env = min(1.0, j / (0.03 * RATE)) * min(1.0, (n_samples(length) - j) / (0.08 * RATE))
            out[i] += v * env
    # 高い成分を少し丸める
    return resonator(out, base * 3.0, 0.7)


def make_buzzer(sec, freq, tremolo=0.0):
    """ブザー。矩形波に近い濁った音。"""
    count = n_samples(sec)
    out = []
    for i in range(count):
        t = i / RATE
        v = (1.0 if math.sin(TAU * freq * t) > 0.0 else -1.0) + 0.6 * (1.0 if math.sin(TAU * freq * 1.41 * t) > 0.0 else -1.0)
        env = min(1.0, i / (0.01 * RATE)) * min(1.0, (count - i) / (0.06 * RATE))
        if tremolo > 0.0:
            env *= 0.75 + 0.25 * math.sin(TAU * tremolo * t)
        out.append(v * env)
    return resonator(out, freq * 4.0, 0.8)


def make_notes(notes, note_sec, dec):
    """音階を順に鳴らす。notes は周波数のリスト。"""
    step = n_samples(note_sec)
    count = step * (len(notes) - 1) + n_samples(dec)
    out = [0.0] * count
    for k, freq in enumerate(notes):
        for j in range(n_samples(dec)):
            i = k * step + j
            if i >= count:
                break
            t = j / RATE
            out[i] += (math.sin(TAU * freq * t) + 0.3 * math.sin(TAU * freq * 2.0 * t)) * decay(j, dec) * attack(j)
    return out


def make_beeps(freq, beep_sec, gap_sec, times):
    out = []
    for k in range(times):
        for j in range(n_samples(beep_sec)):
            t = j / RATE
            env = min(1.0, j / (0.004 * RATE)) * min(1.0, (n_samples(beep_sec) - j) / (0.01 * RATE))
            out.append(math.sin(TAU * freq * t) * env)
        if k < times - 1:
            out.extend([0.0] * n_samples(gap_sec))
    return out


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out_dir = os.path.normpath(os.path.join(here, "..", "assets", "sfx"))
    os.makedirs(out_dir, exist_ok=True)
    rng = random.Random(20261201)

    sounds = {
        # 鳴らし続ける音
        "cut_loop": (make_cut_loop(rng), 0.8),
        "motor_loop": (make_motor_loop(rng), 0.7),
        # 前工程
        "done": (tones(n_samples(0.28), [(320.0, 1.0, 0.20), (870.0, 0.6, 0.14), (1410.0, 0.4, 0.09)], 0.28), 0.85),
        "pass": (make_sweep(n_samples(0.30), 620.0, 180.0, 0.30, rng, 0.25), 0.7),
        "shift_change": (make_horn(1.15, 196.0, [(0.0, 0.34), (0.44, 0.66)]), 0.85),
        # 後工程
        "pick": (tones(n_samples(0.09), [(1250.0, 1.0, 0.06), (2500.0, 0.3, 0.03)], 0.09), 0.7),
        "shave": (make_shave(rng), 0.75),
        "weld": (make_weld(rng), 0.85),
        "gauge": (tones(n_samples(0.18), [(180.0, 1.0, 0.14), (540.0, 0.35, 0.06), (2100.0, 0.15, 0.02)], 0.18), 0.8),
        "ok_pass": (make_notes([880.0, 1318.5], 0.11, 0.42), 0.8),
        "ok_fail": (make_buzzer(0.45, 110.0), 0.8),
        "scrap": (tones(n_samples(0.55), [(410.0, 1.0, 0.45), (1090.0, 0.7, 0.30), (1730.0, 0.5, 0.20), (2650.0, 0.35, 0.12)], 0.55), 0.85),
        # 画面と時間
        "click": (tones(n_samples(0.05), [(1800.0, 1.0, 0.03)], 0.05), 0.6),
        "warning": (make_beeps(1000.0, 0.12, 0.10, 2), 0.7),
        "time_up": (make_buzzer(1.2, 150.0, tremolo=9.0), 0.85),
        "result": (make_notes([523.25, 659.25, 783.99], 0.12, 0.5), 0.8),
    }
    for name, (samples, peak) in sounds.items():
        path = os.path.join(out_dir, name + ".wav")
        write_wav(path, samples, peak)
        sys.stdout.write("%-14s %5.2f s  %7d bytes\n" % (name, len(samples) / RATE, os.path.getsize(path)))


if __name__ == "__main__":
    main()
