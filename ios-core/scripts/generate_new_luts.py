"""Generate 33^3 3D LUTs for GR3 Neg, Lumix L, and Inst P (red changes fastest).

v2.3 calibration based on real-device feedback:
- GR3 Neg: Crisp, airy, transparent Ricoh GR III Negative Film look (cleaner highlights,
  clear lifted micro-clarity midtones, grounded crisp blacks, cool clean neutral-slate tint).
- Lumix L: Rich, vibrant, cinema-pleasing Panasonic Lumix color science (flattering warm
  golden skin & sunlight, rich lush foliage greens, deep cinema cyan-blue skies, smooth rolloff).
- Inst P: Creamy yellow-green vintage instant film with matte lifted blacks and warm skin.
"""

from pathlib import Path


def clamp(v: float, lo: float = 0.0, hi: float = 1.0) -> float:
    return lo if v < lo else (hi if v > hi else v)


def smoothstep(low: float, high: float, value: float) -> float:
    t = clamp((value - low) / (high - low))
    return t * t * (3.0 - 2.0 * t)


def mix(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def s_curve(x: float, strength: float, pivot: float = 0.5) -> float:
    x = clamp(x)
    centered = x - pivot
    envelope = 1.0 - min(1.0, abs(centered) * 2.0)
    return clamp(x + strength * centered * envelope)


def grade_gr3_neg(r: float, g: float, b: float):
    """Ricoh GR III sample-calibrated street look (v2.4.1):
    quantified from 5 real GR3 sample frames (indoor sunlit portrait, sunset wall,
    backlit harbor, bright beach sky, street orange barrier + crisp blue sky).
    Features grounded charcoal-warm blacks (no milky lift), punchy transparent contrast,
    crisp cyan-tinted clear blue skies, clean airy white clouds, and rich amber-orange
    warm highlights/wood tones.
    """
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    sat = max(r, g, b) - min(r, g, b)
    shadows = (1.0 - smoothstep(0.02, 0.34, luma)) * smoothstep(0.0, 0.04, luma)
    highs = smoothstep(0.66, 0.96, luma)
    neutral_high = highs * (1.0 - smoothstep(0.08, 0.30, sat))

    # Punchy GR3 daylight S-curve: deep grounded low-mids (matching sample p50 ~0.15-0.28) + crisp open highlights.
    def gr_curve(x: float) -> float:
        x = clamp(x)
        deep = pow(x, 1.24)
        punch = s_curve(deep, 0.36, 0.45)
        open_hi = punch + 0.055 * smoothstep(0.58, 0.92, x) * (1.0 - smoothstep(0.95, 1.0, x))
        return clamp(open_hi)

    nr = gr_curve(r)
    ng = gr_curve(g)
    nb = gr_curve(b)

    # Slightly punchy Positive/Negative hybrid saturation (rich colors, clean neutrals).
    nl = 0.2126 * nr + 0.7152 * ng + 0.0722 * nb
    sat_scale = mix(1.06, 0.92, smoothstep(0.75, 1.0, luma))
    nr = nl + (nr - nl) * sat_scale
    ng = nl + (ng - nl) * sat_scale
    nb = nl + (nb - nl) * sat_scale

    # Selective color separation matching the 5 real GR3 samples:
    # 1. Crisp cyan-blue skies & sea (sample sky ~[0.32, 0.52, 0.61]).
    blue_mask = smoothstep(0.03, 0.28, b - r) * smoothstep(0.05, 0.26, sat)
    # 2. Rich amber-orange wood, sunset light & street barriers without jaundicing bright skin.
    warm_mask = smoothstep(0.04, 0.30, r - b) * smoothstep(0.05, 0.28, sat) * (1.0 - 0.35 * highs)
    # 3. Grounded deep street foliage greens.
    green_mask = smoothstep(0.03, 0.26, g - max(r, b)) * smoothstep(0.05, 0.25, sat)

    nr += 0.014 * shadows - 0.004 * neutral_high - 0.052 * blue_mask + 0.048 * warm_mask + 0.012 * green_mask
    ng += 0.004 * shadows + 0.006 * neutral_high + 0.030 * blue_mask + 0.010 * warm_mask - 0.040 * green_mask
    nb += -0.014 * shadows + 0.008 * neutral_high + 0.022 * blue_mask - 0.044 * warm_mask - 0.024 * green_mask

    return (clamp(nr), clamp(ng), clamp(nb))


def grade_lumix_l(r: float, g: float, b: float):
    """Panasonic Lumix cinema color science (v2.3 richer & more pleasing color):
    vibrant yet natural filmic saturation, flattering warm-golden skin & sunlit highlights,
    deep rich cinema teal-blue skies, lush emerald-natural foliage, velvety smooth highlight rolloff.
    """
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    sat = max(r, g, b) - min(r, g, b)
    shadows = (1.0 - smoothstep(0.04, 0.44, luma)) * smoothstep(0.0, 0.07, luma)
    mids = smoothstep(0.14, 0.46, luma) * (1.0 - smoothstep(0.56, 0.88, luma))
    highs = smoothstep(0.52, 0.96, luma)

    # Luminous cinematic tone curve with open airy shadows and smooth warm shoulder.
    def lumix_curve(x: float) -> float:
        x = clamp(x)
        rich = s_curve(pow(x, 0.91), 0.18, 0.48)
        shoulder = rich - 0.036 * smoothstep(0.76, 1.0, rich) * (rich - 0.76) * 2.0
        return clamp(0.014 + 0.978 * shoulder)

    nr = lumix_curve(r)
    ng = lumix_curve(g)
    nb = lumix_curve(b)

    # Pleasing rich Lumix saturation boost in clean midtones, protected in extreme highlights.
    nl = 0.2126 * nr + 0.7152 * ng + 0.0722 * nb
    sat_boost = mix(1.14, 1.24, mids) * mix(1.0, 0.88, smoothstep(0.78, 1.0, luma))
    nr = nl + (nr - nl) * sat_boost
    ng = nl + (ng - nl) * (sat_boost * 0.97)
    nb = nl + (nb - nl) * (sat_boost * 1.02)

    # Signature Lumix color richness: warm luminous skin/sunlight, rich deep sky, lush clean greens.
    skin_mask = smoothstep(0.03, 0.28, r - b) * smoothstep(-0.04, 0.24, r - g) * smoothstep(0.04, 0.28, sat)
    green_mask = smoothstep(0.03, 0.26, g - max(r, b)) * smoothstep(0.05, 0.28, sat)
    sky_mask = smoothstep(0.03, 0.28, b - r) * smoothstep(0.06, 0.28, sat)

    nr += -0.012 * shadows + 0.032 * highs + 0.042 * skin_mask - 0.018 * green_mask - 0.022 * sky_mask
    ng += 0.006 * shadows + 0.018 * highs + 0.014 * skin_mask + 0.026 * green_mask + 0.014 * sky_mask
    nb += 0.022 * shadows - 0.026 * highs - 0.032 * skin_mask - 0.014 * green_mask + 0.028 * sky_mask

    return (clamp(nr), clamp(ng), clamp(nb))


def grade_inst_p(r: float, g: float, b: float):
    """Instant film (Instax / Polaroid) inspired look:
    noticeable matte lifted blacks, creamy yellow-green retro cast, warm orange-red skin,
    soft dreamy highlights with vintage paper compression.
    """
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    sat = max(r, g, b) - min(r, g, b)
    shadows = 1.0 - smoothstep(0.02, 0.52, luma)
    highs = smoothstep(0.48, 0.98, luma)

    def instant_curve(x: float) -> float:
        x = clamp(x)
        soft = 0.095 + 0.835 * pow(x, 0.93)
        return clamp(s_curve(soft, 0.12, 0.52))

    nr = instant_curve(r)
    ng = instant_curve(g)
    nb = instant_curve(b)

    nl = 0.2126 * nr + 0.7152 * ng + 0.0722 * nb
    nr = nl + (nr - nl) * 0.82
    ng = nl + (ng - nl) * 0.78
    nb = nl + (nb - nl) * 0.68

    skin_mask = smoothstep(0.03, 0.28, r - b) * smoothstep(0.04, 0.28, sat)
    nr += 0.012 * shadows + 0.056 * highs + 0.052 * skin_mask
    ng += 0.044 * shadows + 0.044 * highs + 0.008 * skin_mask
    nb += 0.008 * shadows - 0.072 * highs - 0.052 * skin_mask

    return (clamp(nr), clamp(ng), clamp(nb))


def write_cube(path: Path, title: str, grader):
    size = 33
    lines = [
        f'# Original {title} inspired 3D LUT for FRAME camera.',
        f'TITLE "{title}"',
        f'LUT_3D_SIZE {size}',
        'DOMAIN_MIN 0.0 0.0 0.0',
        'DOMAIN_MAX 1.0 1.0 1.0',
    ]
    entries = []
    for blue in range(size):
        b = blue / (size - 1)
        for green in range(size):
            g = green / (size - 1)
            for red in range(size):
                r = red / (size - 1)
                rgb = grader(r, g, b)
                entries.append(rgb)
                lines.append(' '.join(f'{c:.6f}' for c in rgb))
    path.write_text('\n'.join(lines) + '\n', encoding='utf-8', newline='\n')
    print(f'Generated {path.name}: {len(entries)} entries')
    return entries


def load_cube(path: Path):
    lines = path.read_text(encoding='utf-8').splitlines()
    return [
        tuple(map(float, line.split()))
        for line in lines
        if line and not line.startswith(('#', 'TITLE', 'LUT_', 'DOMAIN_'))
    ]


def main():
    root = Path(__file__).resolve().parent.parent
    write_cube(root / 'GR3Neg.cube', 'GR3 Neg', grade_gr3_neg)
    write_cube(root / 'LumixL.cube', 'Lumix L', grade_lumix_l)
    write_cube(root / 'InstP.cube', 'Inst P', grade_inst_p)

    all_luts = [
        'CPM35.cube', 'FujiNC.cube', 'DClassic.cube', 'CCD-R.cube', '135Half.cube',
        'GR3Neg.cube', 'LumixL.cube', 'InstP.cube',
    ]
    loaded = {name: load_cube(root / name) for name in all_luts}
    min_pair = (1.0, '', '')
    for i, left in enumerate(all_luts):
        for right in all_luts[i + 1:]:
            diff = sum(
                abs(a - b)
                for lrgb, rrgb in zip(loaded[left], loaded[right])
                for a, b in zip(lrgb, rrgb)
            ) / (33 ** 3 * 3)
            if diff < min_pair[0]:
                min_pair = (diff, left, right)
            if diff <= 0.042:
                print(f'WARN close pair: {left} vs {right} = {diff:.4f}')
    print(f'Min pairwise mean_abs across all {len(all_luts)} LUTs: {min_pair[1]} vs {min_pair[2]} = {min_pair[0]:.4f}')


if __name__ == '__main__':
    main()
