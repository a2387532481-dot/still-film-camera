"""Generate 33^3 3D LUTs for GR3 Neg, Lumix L, and Inst P (red changes fastest).

All three looks are original photographic approximations designed to stay
unmistakably distinct from the existing five looks (CPM35, FujiNC, DClassic,
CCD-R, 135Half) while remaining natural on real-world scenes.
"""

from pathlib import Path
import math


def clamp(v: float, lo: float = 0.0, hi: float = 1.0) -> float:
    return lo if v < lo else (hi if v > hi else v)


def smoothstep(low: float, high: float, value: float) -> float:
    t = clamp((value - low) / (high - low))
    return t * t * (3.0 - 2.0 * t)


def mix(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def s_curve(x: float, strength: float, pivot: float = 0.5) -> float:
    x = clamp(x)
    # Smooth contrast S-curve centered around pivot.
    centered = x - pivot
    envelope = 1.0 - min(1.0, abs(centered) * 2.0)
    return clamp(x + strength * centered * envelope)


def grade_gr3_neg(r: float, g: float, b: float):
    """Ricoh GR III Negative Film inspired street look:
    grounded deep blacks with cool slate-blue shadows, muted neutral-cool midtones,
    restrained yellow-olive greens, cyan-shifted blues, crisp medium-high contrast,
    and cool-white highlights with a hint of cyan.
    """
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    sat = max(r, g, b) - min(r, g, b)
    shadows = (1.0 - smoothstep(0.04, 0.42, luma)) * smoothstep(0.0, 0.05, luma)
    mids = smoothstep(0.15, 0.45, luma) * (1.0 - smoothstep(0.55, 0.88, luma))
    highs = smoothstep(0.58, 0.94, luma) * (1.0 - smoothstep(0.96, 1.0, luma))

    # Grounded blacks (slightly pulled down) + crisp street S-curve contrast.
    nr = s_curve(pow(clamp(r), 1.09), 0.36, 0.48)
    ng = s_curve(pow(clamp(g), 1.08), 0.34, 0.48)
    nb = s_curve(pow(clamp(b), 1.05), 0.30, 0.48)

    # Restrained street desaturation (stronger in midtones).
    nl = 0.2126 * nr + 0.7152 * ng + 0.0722 * nb
    sat_scale = mix(0.74, 0.66, mids)
    nr = nl + (nr - nl) * sat_scale
    ng = nl + (ng - nl) * sat_scale
    nb = nl + (nb - nl) * sat_scale

    # Selective hue sculpting: olive-yellow muted greens & slate-cyan blues.
    green_mask = smoothstep(0.02, 0.28, g - max(r, b)) * smoothstep(0.05, 0.25, sat)
    blue_mask = smoothstep(0.02, 0.28, b - max(r, g)) * smoothstep(0.05, 0.25, sat)

    nr += -0.024 * shadows - 0.010 * highs + 0.036 * green_mask - 0.028 * blue_mask
    ng += -0.008 * shadows + 0.004 * highs - 0.028 * green_mask + 0.026 * blue_mask
    nb += 0.036 * shadows + 0.012 * highs - 0.046 * green_mask - 0.018 * blue_mask

    # Crisp clean black floor (no milky lift) and cool highlight rolloff.
    nr = clamp(nr * 0.985)
    ng = clamp(ng * 0.992)
    nb = clamp(nb * 1.005)
    return (nr, ng, nb)


def grade_lumix_l(r: float, g: float, b: float):
    """Panasonic Lumix L.Classic Neo / cinema natural look:
    crisp clean cinema highlight rolloff, cool neutral-teal shadows without magenta cast,
    natural warm-orange skin & amber tones, cleaner & cooler than Fuji NC, softer than CCD-R.
    """
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    sat = max(r, g, b) - min(r, g, b)
    shadows = (1.0 - smoothstep(0.04, 0.48, luma)) * smoothstep(0.0, 0.06, luma)
    highs = smoothstep(0.55, 0.96, luma)

    # Clean modern cinema curve: grounded deep blacks, crisp open midtones, soft shoulder.
    def cine_curve(x: float) -> float:
        x = clamp(x)
        base = 0.006 + 0.968 * pow(x, 0.96)
        shoulder = base - 0.045 * smoothstep(0.72, 1.0, base) * (base - 0.72) * 2.1
        return clamp(shoulder)

    nr = cine_curve(r)
    ng = cine_curve(g)
    nb = cine_curve(b)

    # Restrained modern cinema saturation.
    nl = 0.2126 * nr + 0.7152 * ng + 0.0722 * nb
    nr = nl + (nr - nl) * 0.84
    ng = nl + (ng - nl) * 0.88
    nb = nl + (nb - nl) * 0.90

    # Cool clean teal shadow & neutral balance, warm-orange skin protection, zero magenta.
    skin_mask = smoothstep(0.04, 0.30, r - b) * smoothstep(-0.04, 0.22, r - g) * smoothstep(0.05, 0.30, sat)
    magenta_mask = smoothstep(0.04, 0.26, min(r, b) - g)
    sky_mask = smoothstep(0.03, 0.28, b - r) * smoothstep(0.06, 0.30, sat)

    nr += -0.036 * shadows + 0.030 * skin_mask - 0.026 * magenta_mask - 0.026 * sky_mask - 0.018 * highs
    ng += 0.008 * shadows + 0.008 * skin_mask + 0.022 * magenta_mask + 0.018 * sky_mask - 0.002 * highs
    nb += 0.032 * shadows - 0.024 * skin_mask - 0.018 * magenta_mask + 0.024 * sky_mask + 0.014 * highs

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

    # Pronounced instant-film matte black lift (~0.095) and creamy paper ceiling (~0.93).
    def instant_curve(x: float) -> float:
        x = clamp(x)
        soft = 0.095 + 0.835 * pow(x, 0.93)
        return clamp(s_curve(soft, 0.12, 0.52))

    nr = instant_curve(r)
    ng = instant_curve(g)
    nb = instant_curve(b)

    # Nostalgic pastel instant film saturation compression.
    nl = 0.2126 * nr + 0.7152 * ng + 0.0722 * nb
    nr = nl + (nr - nl) * 0.82
    ng = nl + (ng - nl) * 0.78
    nb = nl + (nb - nl) * 0.68

    # Signature creamy yellow-green overall cast + warm orange-red skin + matte teal-green shadows.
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
