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
    """Ricoh GR III Negative Film inspired street look (v2.3 clearer & more transparent):
    clean airy midtone transparency, crisp cool-white highlights without murky grey veil,
    grounded deep blacks with restrained cool slate-blue shadows, restrained street saturation.
    """
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    sat = max(r, g, b) - min(r, g, b)
    shadows = (1.0 - smoothstep(0.03, 0.36, luma)) * smoothstep(0.0, 0.05, luma)
    mids = smoothstep(0.16, 0.48, luma) * (1.0 - smoothstep(0.58, 0.90, luma))
    highs = smoothstep(0.55, 0.96, luma)

    # Airy transparent gamma (slightly brighter clean midtones) + crisp street S-curve.
    def airy_curve(x: float) -> float:
        x = clamp(x)
        # Keep true deep blacks grounded while lifting upper-mid transparency cleanly.
        lifted = pow(x, 0.93)
        return clamp(s_curve(lifted, 0.28, 0.44))

    nr = airy_curve(r)
    ng = airy_curve(g)
    nb = airy_curve(b)

    # Clean street desaturation without dull muddy look.
    nl = 0.2126 * nr + 0.7152 * ng + 0.0722 * nb
    sat_scale = mix(0.84, 0.78, mids)
    nr = nl + (nr - nl) * sat_scale
    ng = nl + (ng - nl) * sat_scale
    nb = nl + (nb - nl) * sat_scale

    # Cool clean highlights + crisp slate-blue shadows + clean olive-toned greens.
    green_mask = smoothstep(0.02, 0.28, g - max(r, b)) * smoothstep(0.05, 0.25, sat)
    blue_mask = smoothstep(0.02, 0.28, b - max(r, g)) * smoothstep(0.05, 0.25, sat)

    nr += -0.026 * shadows - 0.012 * highs + 0.022 * green_mask - 0.026 * blue_mask
    ng += -0.004 * shadows + 0.008 * highs - 0.016 * green_mask + 0.024 * blue_mask
    nb += 0.034 * shadows + 0.022 * highs - 0.030 * green_mask + 0.008 * blue_mask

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

    # Rich cinematic tone curve with deep velvety shadow anchor and gentle warm shoulder.
    def lumix_curve(x: float) -> float:
        x = clamp(x)
        rich = s_curve(pow(x, 1.03), 0.24, 0.48)
        shoulder = rich - 0.038 * smoothstep(0.74, 1.0, rich) * (rich - 0.74) * 2.0
        return clamp(0.008 + 0.984 * shoulder)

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
