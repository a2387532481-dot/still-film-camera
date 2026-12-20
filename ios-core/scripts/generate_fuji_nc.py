"""Generate the original Fuji NC inspired 33^3 sRGB LUT (red changes fastest).

This is an approximation with nearly neutral slate shadows, restrained foliage,
a crisp tone curve and neutral-warm highlights, rather than an official profile.
Grain and halation are applied separately by the Metal pipeline.
"""

from pathlib import Path


def smoothstep(low, high, value):
    t = max(0.0, min(1.0, (value - low) / (high - low)))
    return t * t * (3.0 - 2.0 * t)


def grade(red, green, blue):
    luma = 0.2126 * red + 0.7152 * green + 0.0722 * blue
    # Keep split-toning out of neutral midtones and avoid tinting black/white endpoints.
    shadows = (1.0 - smoothstep(0.06, 0.32, luma)) * smoothstep(0.0, 0.08, luma)
    highlights = smoothstep(0.58, 0.95, luma) * (1.0 - smoothstep(0.94, 1.0, luma))
    foliage = smoothstep(0.0, 0.30, green - max(red, blue))
    # Restrained saturation and contrast keep skin and skies natural.
    channels = [luma + (c - luma) * 0.94 for c in (red, green, blue)]
    channels = [0.012 + 0.976 * (c + 0.22 * (c - 0.5) * (1.0 - abs(2.0 * c - 1.0)))
                for c in channels]
    channels[0] += -0.0015 * shadows + 0.006 * highlights + 0.012 * foliage
    channels[1] += -0.0005 * shadows + 0.001 * highlights - 0.010 * foliage
    channels[2] += 0.002 * shadows - 0.006 * highlights - 0.016 * foliage
    return tuple(max(0.0, min(1.0, c)) for c in channels)


def main():
    size = 33
    lines = [
        '# Original Classic Negative inspired look; not an official Fujifilm LUT.',
        'TITLE "Fuji NC"',
        f'LUT_3D_SIZE {size}',
        'DOMAIN_MIN 0.0 0.0 0.0',
        'DOMAIN_MAX 1.0 1.0 1.0',
    ]
    for blue in range(size):
        for green in range(size):
            for red in range(size):
                rgb = grade(red / (size - 1), green / (size - 1), blue / (size - 1))
                lines.append(' '.join(f'{c:.6f}' for c in rgb))
    destination = Path(__file__).resolve().parent.parent / 'FujiNC.cube'
    destination.write_text('\n'.join(lines) + '\n', encoding='utf-8', newline='\n')
    print(f'Generated {destination.name}: {size}^3 = {size ** 3} RGB entries')


if __name__ == '__main__':
    main()
