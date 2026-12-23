"""Generate 33^3 3D LUTs for GR3 Neg, Lumix L, Inst P, and CCD-R (red changes fastest).

v2.4.3 real-device calibrated color science:
- GR3 Neg (v2.4.1, 5 real Ricoh GR3 samples): Grounded charcoal-warm blacks, punchy street
  contrast, clear cyan-blue skies, and rich deep amber-orange accents.
- Lumix L (v2.4.3, haze-free 11-sample calibration): True zero-anchored crisp blacks (no grey
  veil/haze), open clear midtones, Osaka-sky cyan-blue separation, glowing orange/yellow &
  coral-pink sunset tones, fresh emerald greens, and fair rosy-natural skin.
- CCD-R (v2.4.3, de-blued millennium compact digital): Clean crisp cool-white clarity without
  heavy blue ink cast, bright airy highlights, natural porcelain skin, and light clean sky.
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
    """Panasonic Lumix 11-sample calibrated cinema color science (v2.4.3 haze-free):
    eliminates lifted grey veil by anchoring true black at 0.0 and keeping shadows crisp,
    while preserving signature high-clarity cyan-blue skies, luminous glowing orange/yellow
    & coral-pink sunset separation, fresh vivid greens, and fair rosy-natural skin.
    """
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    sat = max(r, g, b) - min(r, g, b)
    # Strictly fade tint out near true black so deep shadows stay crisp and haze-free.
    shadows = (1.0 - smoothstep(0.08, 0.42, luma)) * smoothstep(0.03, 0.12, luma)
    mids = smoothstep(0.14, 0.48, luma) * (1.0 - smoothstep(0.60, 0.92, luma))
    highs = smoothstep(0.62, 0.96, luma)
    neutral_high = highs * (1.0 - smoothstep(0.08, 0.28, sat))

    # Crisp, clear Lumix cinema tone curve: true black anchor (0 -> 0), clear punchy midtones,
    # and smooth creamy highlight shoulder (distinctly brighter than GR3 without any milky lift).
    def lumix_curve(x: float) -> float:
        x = clamp(x)
        clean = pow(x, 1.03)
        crisp = s_curve(clean, 0.22, 0.48)
        shoulder = crisp - 0.024 * smoothstep(0.80, 1.0, crisp) * (crisp - 0.80) * 2.0
        return clamp(shoulder)

    nr = lumix_curve(r)
    ng = lumix_curve(g)
    nb = lumix_curve(b)

    # Rich, clean Lumix saturation boost in midtones, protected in extreme highlights.
    nl = 0.2126 * nr + 0.7152 * ng + 0.0722 * nb
    sat_boost = mix(1.14, 1.24, mids) * mix(1.0, 0.90, smoothstep(0.80, 1.0, luma))
    nr = nl + (nr - nl) * sat_boost
    ng = nl + (ng - nl) * sat_boost
    nb = nl + (nb - nl) * (sat_boost * 1.03)

    # Selective color separation calibrated to the 11 Panasonic Lumix samples:
    # 1. Signature luminous Osaka cyan-blue sky (suppress R, lift G & clean B, avoid purple cast).
    sky_mask = smoothstep(0.02, 0.26, b - r) * smoothstep(0.05, 0.26, sat)
    # 2. Glowing vivid orange/yellow (sunflowers, Hanshin signs, sunlit peaks/buildings).
    orange_mask = (
        smoothstep(0.04, 0.30, r - b)
        * smoothstep(0.02, 0.28, g - b)
        * smoothstep(0.05, 0.28, sat)
    )
    # 3. Sunset coral-pink & rosy skin highlights.
    coral_mask = (
        smoothstep(0.04, 0.28, r - g)
        * (1.0 - smoothstep(0.18, 0.48, g - b))
        * smoothstep(0.04, 0.26, sat)
    )
    # 4. Fresh clean emerald foliage & alpine meadow greens.
    green_mask = smoothstep(0.03, 0.26, g - max(r, b)) * smoothstep(0.05, 0.26, sat)

    # Zero-luma-lift shadow coolness (-0.006, 0, +0.006) keeps shadows crisp without fogging.
    nr += (
        -0.006 * shadows
        - 0.002 * neutral_high
        - 0.068 * sky_mask
        + 0.054 * orange_mask
        + 0.024 * coral_mask
        - 0.024 * green_mask
    )
    ng += (
        0.000 * shadows
        + 0.003 * neutral_high
        + 0.042 * sky_mask
        + 0.022 * orange_mask
        - 0.006 * coral_mask
        + 0.034 * green_mask
    )
    nb += (
        +0.006 * shadows
        + 0.004 * neutral_high
        + 0.040 * sky_mask
        - 0.046 * orange_mask
        + 0.010 * coral_mask
        - 0.012 * green_mask
    )

    return (clamp(nr), clamp(ng), clamp(nb))


def grade_ccd_r(r: float, g: float, b: float):
    """Millennium compact CCD digital look (v2.4.3 de-blued):
    crisp airy cool-white clarity without heavy blue ink cast; grounded deep blacks,
    bright porcelain-clear skin & highlights, subtle clean cool tint, and gentle pastel cyan sky.
    """
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    sat = max(r, g, b) - min(r, g, b)
    shadows = (1.0 - smoothstep(0.06, 0.40, luma)) * smoothstep(0.02, 0.10, luma)
    mids = smoothstep(0.12, 0.50, luma) * (1.0 - smoothstep(0.65, 0.94, luma))
    highs = smoothstep(0.55, 0.95, luma)

    # Bright, airy compact-CCD response: slightly lifted bright midtones & crisp clean highs,
    # anchored near true black so images feel translucent and fresh rather than muddy.
    def ccd_curve(x: float) -> float:
        x = clamp(x)
        bright = pow(x, 0.89)
        crisp = s_curve(bright, 0.14, 0.44)
        return clamp(crisp)

    nr = ccd_curve(r)
    ng = ccd_curve(g)
    nb = ccd_curve(b)

    # Slightly restrained, translucent cool-pastel saturation (never neon blue).
    nl = 0.2126 * nr + 0.7152 * ng + 0.0722 * nb
    sat_scale = mix(0.95, 0.88, highs)
    nr = nl + (nr - nl) * sat_scale
    ng = nl + (ng - nl) * sat_scale
    nb = nl + (nb - nl) * (sat_scale * 0.98)

    # Controlled millennium cool-white balance (~70% less blue cast than legacy CCD-R):
    # protect fair skin from turning purple/cyan while keeping a crisp silver-cool airiness.
    skin_mask = smoothstep(0.03, 0.24, r - b) * smoothstep(-0.02, 0.22, r - g) * smoothstep(0.04, 0.26, sat)
    sky_mask = smoothstep(0.03, 0.28, b - r) * smoothstep(0.05, 0.26, sat)
    green_mask = smoothstep(0.03, 0.25, g - max(r, b)) * smoothstep(0.05, 0.25, sat)

    nr += -0.020 * mids - 0.014 * shadows - 0.008 * highs + 0.022 * skin_mask - 0.024 * sky_mask - 0.012 * green_mask
    ng += +0.006 * mids + 0.004 * shadows + 0.006 * highs + 0.008 * skin_mask + 0.014 * sky_mask + 0.010 * green_mask
    nb += +0.028 * mids + 0.018 * shadows + 0.016 * highs - 0.018 * skin_mask + 0.016 * sky_mask + 0.006 * green_mask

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
    write_cube(root / 'CCD-R.cube', 'CCD-R', grade_ccd_r)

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
