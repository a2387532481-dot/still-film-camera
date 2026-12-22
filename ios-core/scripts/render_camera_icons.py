"""Render 8 realistic 3D-shaded miniature camera icons as transparent PNGs.

Uses numpy + Pillow with physically-inspired brushed metal, pebbled leatherette
normal-mapped shading, knurled dials, Fresnel flash windows, and multi-coated
optical lenses, rendered at 2x supersampling (600x432 -> 300x216).
"""

from pathlib import Path
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H = 600, 432  # 2x supersampling -> final 300x216


def clamp01(a):
    return np.clip(a, 0.0, 1.0)


def rounded_rect_mask(w, h, box, radius):
    img = Image.new("L", (w, h), 0)
    ImageDraw.Draw(img).rounded_rectangle(box, radius=radius, fill=255)
    return np.asarray(img, dtype=np.float32) / 255.0


def circle_mask(w, h, cx, cy, r):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    dist = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    return clamp01(r + 0.75 - dist)


def composite(canvas, rgb, alpha):
    a = clamp01(alpha)[..., None]
    out_a = a + canvas[..., 3:4] * (1.0 - a)
    safe_a = np.where(out_a > 1e-6, out_a, 1.0)
    out_rgb = (rgb * a + canvas[..., :3] * canvas[..., 3:4] * (1.0 - a)) / safe_a
    canvas[..., :3] = out_rgb
    canvas[..., 3:4] = out_a


def drop_shadow(canvas, mask, dx=0, dy=6, blur=10, opacity=0.58):
    img = Image.fromarray((clamp01(mask) * 255).astype(np.uint8), "L")
    img = img.filter(ImageFilter.GaussianBlur(radius=blur))
    arr = np.asarray(img, dtype=np.float32) / 255.0
    shifted = np.zeros_like(arr)
    y0_src = max(0, -dy)
    y1_src = min(H, H - dy)
    x0_src = max(0, -dx)
    x1_src = min(W, W - dx)
    shifted[y0_src + dy:y1_src + dy, x0_src + dx:x1_src + dx] = arr[y0_src:y1_src, x0_src:x1_src]
    rgb = np.zeros((H, W, 3), dtype=np.float32)
    composite(canvas, rgb, shifted * opacity)


def make_leather_texture(w, h, base_rgb, seed=1, grain_strength=0.14):
    rng = np.random.default_rng(seed)
    n1 = rng.normal(0.0, 1.0, (h // 3, w // 3)).astype(np.float32)
    n1_img = Image.fromarray(np.uint8(clamp01(n1 * 0.25 + 0.5) * 255), "L").resize((w, h), Image.Resampling.BILINEAR)
    n1_img = n1_img.filter(ImageFilter.GaussianBlur(radius=0.8))
    hmap = np.asarray(n1_img, dtype=np.float32) / 255.0

    # Fine pebble micro-bumps
    n2 = rng.normal(0.0, 1.0, (h, w)).astype(np.float32)
    hmap = hmap * 0.72 + clamp01(n2 * 0.12 + 0.5) * 0.28

    gx = np.gradient(hmap, axis=1)
    gy = np.gradient(hmap, axis=0)
    # Top-left studio key light
    shade = clamp01(0.92 - gx * 3.8 - gy * 4.4)
    # Soft cylindrical body curvature horizontally + slight vertical rolloff
    xx = np.linspace(-1.0, 1.0, w, dtype=np.float32)[None, :]
    yy = np.linspace(-1.0, 1.0, h, dtype=np.float32)[:, None]
    curve = 1.0 - 0.24 * (xx ** 2) - 0.14 * (yy ** 2) + 0.08 * (-yy)
    factor = curve * (1.0 - grain_strength + grain_strength * 2.0 * shade)
    rgb = np.empty((h, w, 3), dtype=np.float32)
    for c in range(3):
        rgb[..., c] = clamp01(base_rgb[c] * factor)
    return rgb


def make_brushed_metal(w, h, base_rgb, box, seed=10, contrast=0.34, vertical=False):
    rng = np.random.default_rng(seed)
    x0, y0, x1, y1 = box
    bw = max(1, x1 - x0)
    bh = max(1, y1 - y0)

    xx = np.linspace(0.0, 1.0, w, dtype=np.float32)[None, :]
    yy = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    u = clamp01((xx - x0 / w) / max(1e-4, bw / w))
    v = clamp01((yy - y0 / h) / max(1e-4, bh / h))

    # Realistic anisotropic brushed highlight bands
    if not vertical:
        sheen = (
            0.84
            + contrast * 0.55 * np.exp(-((u - 0.22) / 0.14) ** 2)
            + contrast * 0.35 * np.exp(-((u - 0.78) / 0.18) ** 2)
            - contrast * 0.45 * np.exp(-((u - 0.50) / 0.22) ** 2)
            + 0.18 * (1.0 - v)
            - 0.16 * (v ** 2)
        )
        # Fine horizontal brush streaks
        row_noise = rng.normal(0.0, 0.032, (h, 1)).astype(np.float32)
        fine = rng.normal(0.0, 0.012, (h, w)).astype(np.float32)
        tex = sheen + row_noise + fine
    else:
        sheen = 0.88 + contrast * 0.45 * np.exp(-((v - 0.3) / 0.22) ** 2) - 0.15 * (u ** 2)
        col_noise = rng.normal(0.0, 0.03, (1, w)).astype(np.float32)
        tex = sheen + col_noise

    # Crisp top bevel highlight & bottom dark lip
    top_bevel = np.exp(-((v * bh) / 3.2) ** 2) * 0.34
    bot_shadow = np.exp(-(((1.0 - v) * bh) / 3.8) ** 2) * 0.30
    left_rim = np.exp(-((u * bw) / 4.0) ** 2) * 0.20
    right_rim = np.exp(-(((1.0 - u) * bw) / 4.0) ** 2) * 0.18
    factor = clamp01(tex + top_bevel - bot_shadow + left_rim - right_rim * 0.3)

    rgb = np.empty((h, w, 3), dtype=np.float32)
    for c in range(3):
        rgb[..., c] = clamp01(base_rgb[c] * factor)
    return rgb


def draw_knurled_dial(canvas, box, base_rgb, ridges=14, radius=4):
    x0, y0, x1, y1 = box
    mask = rounded_rect_mask(W, H, box, radius=radius)
    drop_shadow(canvas, mask, dx=0, dy=3, blur=4, opacity=0.45)
    bw = max(1, x1 - x0)
    xx = np.linspace(0.0, 1.0, W, dtype=np.float32)[None, :]
    yy = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None]
    u = clamp01((xx - x0 / W) / (bw / W))
    v = clamp01((yy - y0 / H) / max(1e-4, (y1 - y0) / H))
    # Knurling periodic ridges + cylindrical shading
    knurl = 0.5 + 0.5 * np.cos(u * ridges * 2.0 * math.pi)
    cyl = 0.62 + 0.48 * np.sin(u * math.pi) + 0.18 * (1.0 - v)
    factor = clamp01(cyl * (0.76 + 0.34 * knurl))
    rgb = np.empty((H, W, 3), dtype=np.float32)
    for c in range(3):
        rgb[..., c] = clamp01(base_rgb[c] * factor)
    composite(canvas, rgb, mask)


def draw_fresnel_flash(canvas, box, warm=(0.95, 0.91, 0.80), radius=6):
    x0, y0, x1, y1 = box
    outer = rounded_rect_mask(W, H, (x0 - 3, y0 - 3, x1 + 3, y1 + 3), radius=radius + 2)
    bezel = make_brushed_metal(W, H, (0.58, 0.57, 0.54), (x0 - 3, y0 - 3, x1 + 3, y1 + 3), seed=77)
    composite(canvas, bezel, outer)

    mask = rounded_rect_mask(W, H, box, radius=radius)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    u = (xx - x0) / max(1.0, x1 - x0)
    v = (yy - y0) / max(1.0, y1 - y0)
    # Fine vertical Fresnel ridges + bright inner xenon bulb glow
    ribs = 0.86 + 0.14 * np.cos(u * 26.0 * math.pi)
    glow = 0.68 + 0.42 * np.exp(-((u - 0.52) ** 2 / 0.18 + (v - 0.48) ** 2 / 0.25))
    edge = 1.0 - 0.35 * ((u - 0.5) ** 2 + (v - 0.5) ** 2) * 2.2
    factor = clamp01(ribs * glow * edge)
    rgb = np.empty((H, W, 3), dtype=np.float32)
    for c in range(3):
        rgb[..., c] = clamp01(warm[c] * factor)
    composite(canvas, rgb, mask)


def draw_viewfinder(canvas, box, glass_tint=(0.24, 0.35, 0.46), radius=7):
    x0, y0, x1, y1 = box
    bezel_box = (x0 - 4, y0 - 4, x1 + 4, y1 + 4)
    bezel_m = rounded_rect_mask(W, H, bezel_box, radius=radius + 2)
    bezel_rgb = make_brushed_metal(W, H, (0.45, 0.47, 0.50), bezel_box, seed=88)
    composite(canvas, bezel_rgb, bezel_m)

    mask = rounded_rect_mask(W, H, box, radius=radius)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    u = (xx - x0) / max(1.0, x1 - x0)
    v = (yy - y0) / max(1.0, y1 - y0)

    # Dark recessed chamber + inner glass optic rectangle + diagonal glass sheen
    rgb = np.zeros((H, W, 3), dtype=np.float32)
    for c in range(3):
        rgb[..., c] = 0.07 + glass_tint[c] * 0.25 * (1.0 - 0.5 * v)
    inner = rounded_rect_mask(W, H, (x0 + int((x1 - x0) * 0.22), y0 + int((y1 - y0) * 0.20),
                                     x1 - int((x1 - x0) * 0.22), y1 - int((y1 - y0) * 0.20)), radius=4)
    glint = np.exp(-(((u - 0.36) + (v - 0.34) * 0.7) / 0.22) ** 2) * 0.55
    for c in range(3):
        rgb[..., c] = clamp01(rgb[..., c] + inner * (glass_tint[c] * 0.55 + glint))
    # Subtle glass corner specular
    spec = np.exp(-((u - 0.32) ** 2 / 0.025 + (v - 0.32) ** 2 / 0.025)) * 0.55
    rgb = clamp01(rgb + spec[..., None])
    composite(canvas, rgb, mask)


def draw_realistic_lens(
    canvas,
    cx,
    cy,
    outer_r,
    barrel_rgb=(0.76, 0.75, 0.72),
    accent_ring_rgb=None,
    accent_ring_width=0.075,
    coat_a=(0.14, 0.58, 0.62),
    coat_b=(0.34, 0.28, 0.64),
    dark_barrel=False,
):
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    dx = xx - cx
    dy = yy - cy
    dist = np.sqrt(dx * dx + dy * dy)
    ang = np.arctan2(dy, dx)
    rn = dist / max(1.0, outer_r)

    # Cast realistic 3D shadow from protruding lens onto camera body
    lens_mask = circle_mask(W, H, cx, cy, outer_r)
    drop_shadow(canvas, lens_mask, dx=2, dy=11, blur=14, opacity=0.68)

    # 1. Outer knurled/anodized barrel ring with radial anisotropic specular
    aniso = 0.62 + 0.38 * np.cos(ang * 2.0 + 1.1) + 0.16 * np.sin(-ang)
    knurl = 0.90 + 0.10 * np.cos(ang * 72.0) * smoothstep_np(0.84, 0.96, rn)
    bevel_edge = np.exp(-((rn - 0.97) / 0.035) ** 2) * 0.34
    inner_drop = np.exp(-((rn - 0.82) / 0.04) ** 2) * 0.32
    barrel_factor = clamp01(aniso * knurl + bevel_edge - inner_drop)
    barrel_col = np.empty((H, W, 3), dtype=np.float32)
    for c in range(3):
        barrel_col[..., c] = clamp01(barrel_rgb[c] * barrel_factor)
    composite(canvas, barrel_col, lens_mask)

    # 2. Optional signature colored ring (e.g., Ricoh GR blue ring or Leica/Lumix accent)
    if accent_ring_rgb is not None:
        r_hi = outer_r * 0.905
        r_lo = outer_r * (0.905 - accent_ring_width)
        ring_m = circle_mask(W, H, cx, cy, r_hi) * (1.0 - circle_mask(W, H, cx, cy, r_lo))
        ring_spec = 0.74 + 0.42 * np.cos(ang * 2.0 + 0.9) + 0.20 * np.exp(-((ang + 2.3) / 0.7) ** 2)
        ring_col = np.empty((H, W, 3), dtype=np.float32)
        for c in range(3):
            ring_col[..., c] = clamp01(accent_ring_rgb[c] * ring_spec)
        composite(canvas, ring_col, ring_m)

    # 3. Stepped recessed matte-black lens inner barrel with concentric anti-glare baffles
    step1_r = outer_r * (0.81 if accent_ring_rgb is None else 0.79)
    step1_m = circle_mask(W, H, cx, cy, step1_r)
    baffles = 0.075 + 0.038 * np.cos(rn * 68.0) + (0.04 if not dark_barrel else 0.025) * np.cos(ang + 2.2)
    # Thin metallic inner trim ring
    inner_trim = np.exp(-((rn - 0.60) / 0.018) ** 2) * (0.38 if not dark_barrel else 0.24)
    step1_col = np.repeat(clamp01(baffles + inner_trim)[..., None], 3, axis=2)
    composite(canvas, step1_col, step1_m)

    # 4. Multi-coated curved optical glass element
    glass_r = outer_r * 0.56
    glass_m = circle_mask(W, H, cx, cy, glass_r)
    gn = dist / max(1.0, glass_r)

    # Deep optical cavity gradient
    glass_rgb = np.zeros((H, W, 3), dtype=np.float32)
    cavity = 0.04 + 0.14 * (gn ** 2.2)
    for c in range(3):
        glass_rgb[..., c] = cavity

    # Crescent optical coatings (emerald-cyan upper-left & violet-blue lower-right)
    u = dx / max(1.0, glass_r)
    v = dy / max(1.0, glass_r)
    arc1 = np.exp(-((gn - 0.62) / 0.18) ** 2) * np.exp(-((u + 0.42) ** 2 + (v + 0.42) ** 2) / 0.34)
    arc2 = np.exp(-((gn - 0.54) / 0.16) ** 2) * np.exp(-((u - 0.36) ** 2 + (v - 0.38) ** 2) / 0.30)
    # Inner element reflection
    inner_elem = np.exp(-((gn - 0.28) / 0.09) ** 2) * 0.32
    # Crisp studio window specular dot
    spec1 = np.exp(-((u + 0.36) ** 2 / 0.018 + (v + 0.36) ** 2 / 0.014)) * 0.85
    spec2 = np.exp(-((u - 0.24) ** 2 / 0.008 + (v - 0.26) ** 2 / 0.008)) * 0.42

    for c in range(3):
        glass_rgb[..., c] = clamp01(
            glass_rgb[..., c]
            + coat_a[c] * arc1 * 1.15
            + coat_b[c] * arc2 * 0.95
            + coat_a[c] * inner_elem
            + spec1
            + spec2 * 0.75
        )
    # Deep dark aperture pupil in exact center
    pupil = circle_mask(W, H, cx, cy, glass_r * 0.24)
    glass_rgb *= (1.0 - 0.78 * pupil[..., None])
    composite(canvas, glass_rgb, glass_m)


def smoothstep_np(lo, hi, x):
    t = clamp01((x - lo) / max(1e-5, hi - lo))
    return t * t * (3.0 - 2.0 * t)


def add_body_rim_highlight(canvas, mask, strength=0.38):
    # Subtle studio rim light along the outer edge so dark cameras pop cleanly on pure OLED black.
    img = Image.fromarray((clamp01(mask) * 255).astype(np.uint8), "L")
    eroded = img.filter(ImageFilter.MinFilter(5))
    rim = clamp01(mask - np.asarray(eroded, dtype=np.float32) / 255.0)
    yy = np.linspace(0.0, 1.0, H, dtype=np.float32)[:, None]
    rim_weight = (1.0 - 0.45 * yy) * strength
    rgb = np.ones((H, W, 3), dtype=np.float32) * 0.92
    composite(canvas, rgb, rim * rim_weight)


def draw_red_dot(canvas, cx, cy, r=10, color=(0.86, 0.20, 0.16)):
    m = circle_mask(W, H, cx, cy, r)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    u = (xx - cx) / max(1.0, r)
    v = (yy - cy) / max(1.0, r)
    shade = clamp01(0.85 - 0.28 * u - 0.34 * v + 0.45 * np.exp(-((u + 0.32) ** 2 + (v + 0.32) ** 2) / 0.18))
    rgb = np.empty((H, W, 3), dtype=np.float32)
    for c in range(3):
        rgb[..., c] = clamp01(color[c] * shade)
    composite(canvas, rgb, m)


def render_cpm35():
    c = np.zeros((H, W, 4), dtype=np.float32)
    # Top knurled dials (Contax G2 / Leica M6 titanium champagne)
    ti = (0.76, 0.74, 0.69)
    draw_knurled_dial(c, (92, 74, 146, 98), ti, ridges=12)
    draw_knurled_dial(c, (156, 66, 204, 98), ti, ridges=9)
    draw_knurled_dial(c, (214, 68, 286, 98), ti, ridges=16)
    draw_knurled_dial(c, (478, 70, 524, 98), ti, ridges=10)

    body_box = (66, 92, 534, 368)
    body_m = rounded_rect_mask(W, H, body_box, radius=24)
    # Titanium shell + bottom baseplate
    metal = make_brushed_metal(W, H, ti, body_box, seed=11, contrast=0.38)
    composite(c, metal, body_m)
    # Black pebbled leatherette middle band
    leather_box = (66, 162, 534, 344)
    leather_m = body_m * rounded_rect_mask(W, H, leather_box, radius=4)
    leather = make_leather_texture(W, H, (0.14, 0.145, 0.15), seed=21, grain_strength=0.16)
    composite(c, leather, leather_m)
    # Recessed brushed titanium lens mount plate
    mount_m = rounded_rect_mask(W, H, (214, 158, 386, 354), radius=10) * body_m
    composite(c, make_brushed_metal(W, H, (0.72, 0.70, 0.65), (214, 158, 386, 354), seed=12), mount_m)

    draw_fresnel_flash(c, (144, 108, 218, 144))
    draw_viewfinder(c, (406, 104, 488, 156))
    draw_red_dot(c, 232, 178, r=8)
    draw_realistic_lens(c, 300, 256, outer_r=96, barrel_rgb=(0.78, 0.76, 0.71))
    add_body_rim_highlight(c, body_m, strength=0.30)
    return c


def render_fuji_nc():
    c = np.zeros((H, W, 4), dtype=np.float32)
    silver = (0.82, 0.83, 0.84)
    # Signature raised dials + crimson soft-release shutter button
    draw_knurled_dial(c, (106, 62, 158, 94), silver, ridges=12)
    draw_red_dot(c, 132, 56, r=14, color=(0.86, 0.18, 0.16))
    draw_knurled_dial(c, (176, 68, 248, 96), silver, ridges=16)
    draw_knurled_dial(c, (456, 70, 508, 96), silver, ridges=11)

    body_box = (66, 92, 534, 368)
    body_m = rounded_rect_mask(W, H, body_box, radius=20)
    composite(c, make_brushed_metal(W, H, silver, body_box, seed=31, contrast=0.40), body_m)
    leather_m = body_m * rounded_rect_mask(W, H, (66, 168, 534, 348), radius=4)
    composite(c, make_leather_texture(W, H, (0.12, 0.125, 0.13), seed=32, grain_strength=0.18), leather_m)

    # Sculpted vertical ergonomic grip on left
    grip_m = rounded_rect_mask(W, H, (80, 176, 154, 340), radius=14)
    drop_shadow(c, grip_m, dx=4, dy=4, blur=6, opacity=0.45)
    composite(c, make_leather_texture(W, H, (0.16, 0.165, 0.175), seed=33, grain_strength=0.18), grip_m)

    # Hybrid optical viewfinder + rangefinder lever
    draw_viewfinder(c, (400, 106, 486, 156), glass_tint=(0.18, 0.42, 0.46))
    draw_fresnel_flash(c, (318, 114, 376, 144), warm=(0.94, 0.94, 0.90), radius=5)
    draw_realistic_lens(c, 304, 258, outer_r=92, barrel_rgb=(0.84, 0.85, 0.86), coat_a=(0.14, 0.62, 0.56), coat_b=(0.24, 0.36, 0.66))
    add_body_rim_highlight(c, body_m, strength=0.30)
    return c


def render_d_classic():
    c = np.zeros((H, W, 4), dtype=np.float32)
    brass = (0.76, 0.61, 0.42)
    draw_knurled_dial(c, (124, 62, 184, 92), brass, ridges=14)
    draw_knurled_dial(c, (416, 62, 476, 92), brass, ridges=14)
    # Subtle vintage coldshoe
    shoe_m = rounded_rect_mask(W, H, (262, 68, 338, 92), radius=4)
    composite(c, make_brushed_metal(W, H, (0.68, 0.54, 0.38), (262, 68, 338, 92), seed=40), shoe_m)

    body_box = (86, 88, 514, 374)
    body_m = rounded_rect_mask(W, H, body_box, radius=18)
    composite(c, make_brushed_metal(W, H, brass, body_box, seed=41, contrast=0.38), body_m)
    leather_m = body_m * rounded_rect_mask(W, H, (86, 162, 514, 354), radius=4)
    composite(c, make_leather_texture(W, H, (0.39, 0.24, 0.15), seed=42, grain_strength=0.19), leather_m)

    # Dual classic rangefinder windows
    draw_viewfinder(c, (124, 104, 198, 148), glass_tint=(0.30, 0.34, 0.38), radius=5)
    draw_viewfinder(c, (216, 110, 260, 144), glass_tint=(0.45, 0.36, 0.24), radius=4)
    draw_red_dot(c, 456, 204, r=12, color=(0.82, 0.68, 0.46))
    draw_realistic_lens(c, 300, 258, outer_r=94, barrel_rgb=(0.79, 0.65, 0.45), coat_a=(0.56, 0.46, 0.24), coat_b=(0.24, 0.44, 0.54))
    add_body_rim_highlight(c, body_m, strength=0.28)
    return c


def render_ccd_r():
    c = np.zeros((H, W, 4), dtype=np.float32)
    cool_silver = (0.78, 0.82, 0.86)
    draw_knurled_dial(c, (116, 98, 178, 116), (0.86, 0.88, 0.90), ridges=10, radius=3)

    body_box = (66, 112, 534, 352)
    body_m = rounded_rect_mask(W, H, body_box, radius=26)
    composite(c, make_brushed_metal(W, H, cool_silver, body_box, seed=51, contrast=0.46), body_m)

    # Sleek darker brushed center aluminum band (classic IXUS / Cyber-shot stripe)
    band_m = body_m * rounded_rect_mask(W, H, (66, 186, 534, 282), radius=2)
    composite(c, make_brushed_metal(W, H, (0.58, 0.63, 0.68), (66, 186, 534, 282), seed=52, contrast=0.40), band_m)

    # Circular metallic flash + small AF assist LED
    draw_fresnel_flash(c, (438, 134, 496, 172), warm=(0.94, 0.96, 1.0), radius=10)
    draw_red_dot(c, 408, 152, r=7, color=(0.30, 0.66, 0.94))

    # Stepped metallic square-bezel around telescopic silver lens
    bezel_box = (204, 146, 396, 326)
    bezel_m = rounded_rect_mask(W, H, bezel_box, radius=28)
    drop_shadow(c, bezel_m, dx=0, dy=6, blur=10, opacity=0.45)
    composite(c, make_brushed_metal(W, H, (0.86, 0.89, 0.92), bezel_box, seed=53, contrast=0.42), bezel_m)
    draw_realistic_lens(
        c, 300, 236, outer_r=76,
        barrel_rgb=(0.86, 0.88, 0.91),
        accent_ring_rgb=(0.40, 0.72, 0.95),
        accent_ring_width=0.045,
        coat_a=(0.20, 0.62, 0.92),
        coat_b=(0.32, 0.42, 0.82),
    )
    add_body_rim_highlight(c, body_m, strength=0.30)
    return c


def render_135_half():
    c = np.zeros((H, W, 4), dtype=np.float32)
    satin = (0.76, 0.77, 0.68)
    draw_knurled_dial(c, (96, 74, 154, 102), satin, ridges=12)
    draw_knurled_dial(c, (446, 76, 502, 102), satin, ridges=12)

    body_box = (52, 98, 548, 358)
    body_m = rounded_rect_mask(W, H, body_box, radius=18)
    composite(c, make_brushed_metal(W, H, satin, body_box, seed=61, contrast=0.34), body_m)
    leather_m = body_m * rounded_rect_mask(W, H, (52, 160, 548, 338), radius=4)
    composite(c, make_leather_texture(W, H, (0.28, 0.31, 0.21), seed=62, grain_strength=0.18), leather_m)

    # Signature vertical mechanical half-frame divider ridge on right third
    div_m = rounded_rect_mask(W, H, (376, 162, 384, 336), radius=2)
    composite(c, make_brushed_metal(W, H, (0.78, 0.79, 0.68), (376, 162, 384, 336), seed=63, vertical=True), div_m)

    draw_viewfinder(c, (420, 110, 500, 150), glass_tint=(0.30, 0.36, 0.28), radius=5)
    # Vintage coral-orange half-frame film badge
    badge_m = rounded_rect_mask(W, H, (426, 212, 496, 254), radius=8)
    drop_shadow(c, badge_m, dx=0, dy=3, blur=5, opacity=0.4)
    composite(c, make_brushed_metal(W, H, (0.86, 0.42, 0.18), (426, 212, 496, 254), seed=64), badge_m)

    # Signature left-offset mechanical prime lens
    draw_realistic_lens(c, 224, 248, outer_r=86, barrel_rgb=(0.78, 0.79, 0.70), coat_a=(0.54, 0.44, 0.20), coat_b=(0.24, 0.46, 0.42))
    add_body_rim_highlight(c, body_m, strength=0.30)
    return c


def render_gr3_neg():
    """Faithful Ricoh GR III compact street camera: matte charcoal magnesium body,
    sculpted right-hand grip, low-profile hotshoe, and iconic electric metallic BLUE lens ring."""
    c = np.zeros((H, W, 4), dtype=np.float32)
    magnesium = (0.19, 0.20, 0.22)
    # Low-profile hotshoe & matte mode dial
    shoe_m = rounded_rect_mask(W, H, (242, 74, 358, 100), radius=5)
    composite(c, make_brushed_metal(W, H, (0.30, 0.31, 0.34), (242, 74, 358, 100), seed=70), shoe_m)
    draw_knurled_dial(c, (112, 78, 178, 102), (0.28, 0.29, 0.32), ridges=14, radius=4)

    body_box = (66, 98, 534, 366)
    body_m = rounded_rect_mask(W, H, body_box, radius=20)
    # Fine sandblasted magnesium-alloy body finish
    composite(c, make_leather_texture(W, H, magnesium, seed=71, grain_strength=0.09), body_m)

    # Sculpted ergonomic rubberized street grip on viewer's left
    grip_m = rounded_rect_mask(W, H, (76, 118, 168, 352), radius=18)
    drop_shadow(c, grip_m, dx=6, dy=4, blur=10, opacity=0.60)
    composite(c, make_leather_texture(W, H, (0.14, 0.145, 0.16), seed=72, grain_strength=0.17), grip_m)
    # Crisp specular edge along grip ridge
    ridge_m = rounded_rect_mask(W, H, (158, 128, 168, 342), radius=4)
    composite(c, make_brushed_metal(W, H, (0.36, 0.38, 0.42), (158, 128, 168, 342), seed=73, vertical=True), ridge_m * 0.65)

    # Subtle AF assist lamp
    draw_red_dot(c, 474, 146, r=7, color=(0.45, 0.50, 0.56))

    # Iconic Ricoh GR III matte-black lens with metallic electric BLUE ring!
    draw_realistic_lens(
        c, 314, 234, outer_r=102,
        barrel_rgb=(0.24, 0.25, 0.28),
        accent_ring_rgb=(0.14, 0.50, 0.98),
        accent_ring_width=0.072,
        coat_a=(0.16, 0.56, 0.88),
        coat_b=(0.30, 0.34, 0.78),
        dark_barrel=True,
    )
    add_body_rim_highlight(c, body_m, strength=0.52)
    return c


def render_lumix_l():
    """Faithful Panasonic Lumix black-and-silver mirrorless camera: sculpted central EVF prism hump,
    gunmetal top shoulder, textured matte-black leatherette body, large cinema lens & iconic red badge."""
    c = np.zeros((H, W, 4), dtype=np.float32)
    gunmetal = (0.70, 0.72, 0.74)

    # Top control dials
    draw_knurled_dial(c, (108, 78, 174, 108), gunmetal, ridges=14, radius=4)
    draw_knurled_dial(c, (426, 78, 492, 108), gunmetal, ridges=14, radius=4)

    # Sculpted SLR-style central EVF prism hump
    hump_box = (212, 46, 388, 126)
    hump_m = rounded_rect_mask(W, H, hump_box, radius=24)
    drop_shadow(c, hump_m, dx=0, dy=4, blur=8, opacity=0.55)
    composite(c, make_brushed_metal(W, H, (0.28, 0.30, 0.33), hump_box, seed=80, contrast=0.45), hump_m)
    # Brushed silver top cap of EVF hump
    cap_m = hump_m * rounded_rect_mask(W, H, (226, 46, 374, 72), radius=12)
    composite(c, make_brushed_metal(W, H, gunmetal, (226, 46, 374, 72), seed=81), cap_m)

    body_box = (66, 102, 534, 372)
    body_m = rounded_rect_mask(W, H, body_box, radius=24)
    composite(c, make_brushed_metal(W, H, gunmetal, body_box, seed=82, contrast=0.38), body_m)
    leather_m = body_m * rounded_rect_mask(W, H, (66, 166, 534, 354), radius=6)
    composite(c, make_leather_texture(W, H, (0.13, 0.135, 0.145), seed=83, grain_strength=0.17), leather_m)

    # Ergonomic sculpted right grip on left
    grip_m = rounded_rect_mask(W, H, (76, 166, 152, 350), radius=16)
    drop_shadow(c, grip_m, dx=5, dy=4, blur=8, opacity=0.50)
    composite(c, make_leather_texture(W, H, (0.17, 0.175, 0.19), seed=84, grain_strength=0.18), grip_m)

    # Iconic red Lumix/Leica accent dot
    draw_red_dot(c, 464, 198, r=12, color=(0.88, 0.16, 0.16))

    # Large pro cinema prime lens
    draw_realistic_lens(
        c, 300, 248, outer_r=102,
        barrel_rgb=(0.30, 0.31, 0.34),
        accent_ring_rgb=(0.78, 0.79, 0.81),
        accent_ring_width=0.042,
        coat_a=(0.18, 0.56, 0.58),
        coat_b=(0.56, 0.34, 0.24),
        dark_barrel=True,
    )
    add_body_rim_highlight(c, np.maximum(body_m, hump_m), strength=0.40)
    return c


def render_inst_p():
    """Faithful rounded cream-white instant camera (Instax Mini / Dazz Inst C style):
    3D spherical-shaded matte cream body, top film ejection slot, chunky glossy black lens,
    coral-orange tactile shutter button, viewfinder and flash."""
    c = np.zeros((H, W, 4), dtype=np.float32)
    body_box = (118, 38, 482, 394)
    body_m = rounded_rect_mask(W, H, body_box, radius=74)

    # 3D pillowy molded cream plastic shading (true rounded-box normal lighting!)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    cx_b, cy_b = (body_box[0] + body_box[2]) / 2.0, (body_box[1] + body_box[3]) / 2.0
    rx, ry = (body_box[2] - body_box[0]) / 2.0, (body_box[3] - body_box[1]) / 2.0
    u = (xx - cx_b) / rx
    v = (yy - cy_b) / ry
    # Smooth 3D pillow dome shading
    r2 = clamp01(u * u + v * v)
    nx = u * 0.58
    ny = v * 0.58
    nz = np.sqrt(clamp01(1.0 - nx * nx - ny * ny))
    # Key light from upper-left + soft fill
    ndotl = clamp01(nx * (-0.42) + ny * (-0.52) + nz * 0.74)
    rim_ao = 1.0 - 0.18 * (r2 ** 2.4)
    spec = np.exp(-((u + 0.38) ** 2 / 0.26 + (v + 0.44) ** 2 / 0.22)) * 0.12
    cream = (0.955, 0.945, 0.915)
    body_rgb = np.empty((H, W, 3), dtype=np.float32)
    shade = clamp01((0.68 + 0.34 * ndotl) * rim_ao + spec)
    for ch in range(3):
        body_rgb[..., ch] = clamp01(cream[ch] * shade)
    composite(c, body_rgb, body_m)

    # Top horizontal dark film ejection slot
    slot_m = rounded_rect_mask(W, H, (192, 60, 408, 78), radius=8)
    composite(c, np.full((H, W, 3), 0.14, dtype=np.float32), slot_m)

    # Upper-right sleek viewfinder + vertical flash pill
    draw_viewfinder(c, (396, 100, 448, 150), glass_tint=(0.18, 0.22, 0.26), radius=12)
    draw_fresnel_flash(c, (158, 100, 200, 168), warm=(0.96, 0.95, 0.92), radius=12)

    # Tactile coral-orange circular shutter button on left
    shutter_m = circle_mask(W, H, 178, 224, 24)
    drop_shadow(c, shutter_m, dx=2, dy=5, blur=6, opacity=0.35)
    draw_red_dot(c, 178, 224, r=24, color=(0.91, 0.31, 0.21))

    # Chunky offset glossy black instant lens with metallic silver inner ring
    draw_realistic_lens(
        c, 326, 250, outer_r=96,
        barrel_rgb=(0.18, 0.19, 0.21),
        accent_ring_rgb=(0.86, 0.87, 0.88),
        accent_ring_width=0.055,
        coat_a=(0.24, 0.48, 0.62),
        coat_b=(0.44, 0.30, 0.56),
        dark_barrel=True,
    )
    add_body_rim_highlight(c, body_m, strength=0.22)
    return c


def save_icon(rgba_float, out_paths):
    img = Image.fromarray(np.uint8(clamp01(rgba_float) * 255), "RGBA")
    # Tight trim around non-transparent pixels with balanced padding, then fit into 300x216
    bbox = img.getbbox()
    if bbox:
        cropped = img.crop(bbox)
        target_w, target_h = 300, 216
        pad = 12
        scale = min((target_w - pad * 2) / cropped.width, (target_h - pad * 2) / cropped.height)
        nw = max(1, int(round(cropped.width * scale)))
        nh = max(1, int(round(cropped.height * scale)))
        resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)
        final = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
        final.paste(resized, ((target_w - nw) // 2, (target_h - nh) // 2), resized)
    else:
        final = img.resize((300, 216), Image.Resampling.LANCZOS)
    for path in out_paths:
        path.parent.mkdir(parents=True, exist_ok=True)
        final.save(path, format="PNG", optimize=True)
    return final


def main():
    core_dir = Path(__file__).resolve().parent.parent / "CameraIcons"
    expo_dir = Path(__file__).resolve().parent.parent.parent / "FilmCameraExpoUI" / "assets" / "camera-icons"
    preview_path = Path(r"C:\Users\wuhaoming\.gemini\antigravity\brain\3d6500fb-7ffc-4455-aa73-a55746a133f4\scratch\icons_sheet_preview.png")

    renderers = [
        ("cpm35", render_cpm35),
        ("fuji-nc", render_fuji_nc),
        ("d-classic", render_d_classic),
        ("ccd-r", render_ccd_r),
        ("135-half", render_135_half),
        ("gr3-neg", render_gr3_neg),
        ("lumix-l", render_lumix_l),
        ("inst-p", render_inst_p),
    ]

    sheet = Image.new("RGBA", (300 * 4 + 50, 216 * 2 + 40), (0, 0, 0, 255))
    for idx, (preset_id, fn) in enumerate(renderers):
        fname = f"cam_{preset_id.replace('-', '_')}.png"
        rgba = fn()
        final = save_icon(rgba, [core_dir / fname, expo_dir / fname])
        col = idx % 4
        row = idx // 4
        sheet.paste(final, (10 + col * 310, 10 + row * 226), final)
        print(f"Rendered {fname} ({final.size[0]}x{final.size[1]})")

    preview_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(preview_path, format="PNG")
    print(f"Saved preview contact sheet -> {preview_path}")


if __name__ == "__main__":
    main()
