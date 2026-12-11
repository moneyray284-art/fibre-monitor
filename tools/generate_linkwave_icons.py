"""Generate LinkWave's revamped primary AppIcon (fixed Classic Wi-Fi) and all
five replacement alternate designs across every Logo Color variant.

Artwork is drawn at 3x resolution with soft ambient radial glows and downsampled
using Lanczos filtering for crisp, antialiased 1024px PNGs (Default, Dark, Tinted).
"""

from __future__ import annotations

import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[1] / "FibreMonitor/Resources/Assets.xcassets"
SIZE = 1024
SCALE = 3
DESIGNS = {
    "AppIconLaunchArcs": "prism_wave",
    "AppIconMonogramI": "orbital_pulse",
    "AppIconArcsI": "fibre_bolt",
    "AppIconLinkRing": "fibre_prism",
    "AppIconWavefrontW": "infinity_link",
}
LOGO_COLORS = {
    "Cyan": ("#22D3EE", "#22D3EE", "#67E8F9"),
    "Sky": ("#38BDF8", "#38BDF8", "#7DD3FC"),
    "Mint": ("#2DD4BF", "#2DD4BF", "#5EEAD4"),
    "Emerald": ("#34D399", "#34D399", "#6EE7B7"),
    "Indigo": ("#818CF8", "#818CF8", "#A5B4FC"),
    "Violet": ("#A78BFA", "#A78BFA", "#C4B5FD"),
    "Rose": ("#FB7185", "#FB7185", "#FDA4AF"),
    "Amber": ("#FBBF24", "#FBBF24", "#FDE68A"),
}


def rgb(hex_value: str) -> tuple[int, int, int]:
    value = hex_value.removeprefix("#")
    return tuple(int(value[index:index + 2], 16) for index in (0, 2, 4))


def rgba(hex_value: str, alpha: int = 255) -> tuple[int, int, int, int]:
    r, g, b = rgb(hex_value)
    return (r, g, b, alpha)


def blend(top: tuple[int, int, int], bottom: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    return tuple(round(top[index] + (bottom[index] - top[index]) * t) for index in range(3))


def bezier_points(
    start: tuple[float, float],
    control_1: tuple[float, float],
    control_2: tuple[float, float],
    end: tuple[float, float],
    steps: int = 160,
) -> list[tuple[float, float]]:
    points: list[tuple[float, float]] = []
    for index in range(steps + 1):
        t = index / steps
        inv = 1.0 - t
        x = inv**3 * start[0] + 3 * inv**2 * t * control_1[0] + 3 * inv * t**2 * control_2[0] + t**3 * end[0]
        y = inv**3 * start[1] + 3 * inv**2 * t * control_1[1] + 3 * inv * t**2 * control_2[1] + t**3 * end[1]
        points.append((x, y))
    return points


def draw_polyline(
    draw: ImageDraw.ImageDraw,
    points: list[tuple[float, float]],
    color: tuple[int, int, int, int],
    width: float,
    caps: bool = True,
) -> None:
    scaled = [(round(x * SCALE), round(y * SCALE)) for x, y in points]
    scaled_width = max(1, round(width * SCALE))
    draw.line(scaled, fill=color, width=scaled_width, joint="curve")
    if caps and len(scaled) >= 2:
        radius = scaled_width / 2
        for x, y in (scaled[0], scaled[-1]):
            draw.ellipse((x - radius, y - radius, x + radius, y + radius), fill=color)


def draw_curve(
    draw: ImageDraw.ImageDraw,
    pts: tuple[tuple[float, float], tuple[float, float], tuple[float, float], tuple[float, float]],
    color: tuple[int, int, int, int],
    width: float,
) -> None:
    draw_polyline(draw, bezier_points(*pts), color, width, caps=True)


def draw_arc(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    radius: float,
    start_deg: float,
    end_deg: float,
    color: tuple[int, int, int, int],
    width: float,
    steps: int = 180,
) -> None:
    points = []
    for index in range(steps + 1):
        angle = math.radians(start_deg + (end_deg - start_deg) * index / steps)
        points.append((cx + math.cos(angle) * radius, cy + math.sin(angle) * radius))
    draw_polyline(draw, points, color, width, caps=True)


def draw_circle(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    radius: float,
    fill: tuple[int, int, int, int] | None = None,
    outline: tuple[int, int, int, int] | None = None,
    width: float = 0,
) -> None:
    box = (
        round((cx - radius) * SCALE),
        round((cy - radius) * SCALE),
        round((cx + radius) * SCALE),
        round((cy + radius) * SCALE),
    )
    if fill is not None:
        draw.ellipse(box, fill=fill)
    if outline is not None and width > 0:
        draw.ellipse(box, outline=outline, width=max(1, round(width * SCALE)))


def draw_pill_outline(
    draw: ImageDraw.ImageDraw,
    x: float,
    y: float,
    w: float,
    h: float,
    color: tuple[int, int, int, int],
    width: float,
) -> None:
    box = (
        round(x * SCALE),
        round(y * SCALE),
        round((x + w) * SCALE),
        round((y + h) * SCALE),
    )
    draw.rounded_rectangle(
        box,
        radius=round((min(w, h) / 2) * SCALE),
        outline=color,
        width=max(1, round(width * SCALE)),
    )


def make_background(kind: str, glow_hex: str, appearance: str) -> Image.Image:
    if appearance == "tinted":
        return Image.new("RGBA", (SIZE * SCALE, SIZE * SCALE), (0, 0, 0, 0))

    if appearance == "dark":
        top, bottom = rgb("#0C1524"), rgb("#04070D")
        glow_alpha = 58
    elif kind == "classic":
        top, bottom = rgb("#12345B"), rgb("#061324")
        glow_alpha = 76
    else:
        top, bottom = rgb("#0E233A"), rgb("#050B14")
        glow_alpha = 70

    base = Image.new("RGB", (SIZE, SIZE))
    bg_draw = ImageDraw.Draw(base)
    for y in range(SIZE):
        bg_draw.line((0, y, SIZE, y), fill=blend(top, bottom, y / (SIZE - 1)))

    canvas = base.convert("RGBA")

    # Soft radial ambient glow behind the artwork
    glow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    g_draw = ImageDraw.Draw(glow)
    gr, gg, gb = rgb(glow_hex)
    cy = 430 if kind == "classic" else 480
    g_draw.ellipse((150, cy - 340, 874, cy + 340), fill=(gr, gg, gb, glow_alpha))
    glow = glow.filter(ImageFilter.GaussianBlur(radius=140))
    canvas = Image.alpha_composite(canvas, glow)
    return canvas.resize((SIZE * SCALE, SIZE * SCALE), Image.Resampling.BICUBIC)


def draw_classic_wifi(draw: ImageDraw.ImageDraw, primary, soft, _white) -> None:
    """Fixed original Wi-Fi mark: ~66% optical width, centered, refined weights."""
    cx, cy = 512.0, 742.0
    draw_arc(draw, cx, cy, 430.0, 224.0, 316.0, soft, 64.0)
    draw_arc(draw, cx, cy, 294.0, 224.0, 316.0, primary, 64.0)
    draw_arc(draw, cx, cy, 160.0, 224.0, 316.0, primary, 64.0)
    draw_circle(draw, cx, cy, 58.0, fill=soft)


def draw_prism_wave(draw: ImageDraw.ImageDraw, primary, soft, white) -> None:
    """1. Prism Wave — layered luminous fibre-optic ribbons."""
    faint = (soft[0], soft[1], soft[2], round(soft[3] * 0.36))
    mid = (primary[0], primary[1], primary[2], round(primary[3] * 0.56))
    # Upper ghost ribbon
    draw_curve(draw, ((152, 488), (288, 272), (424, 272), (512, 398)), faint, 34.0)
    draw_curve(draw, ((512, 398), (600, 524), (736, 524), (872, 292)), faint, 34.0)
    # Lower secondary ribbon
    draw_curve(draw, ((152, 728), (288, 512), (424, 512), (512, 638)), mid, 46.0)
    draw_curve(draw, ((512, 638), (600, 764), (736, 764), (872, 532)), mid, 46.0)
    # Primary bold wave ribbon
    draw_curve(draw, ((152, 608), (288, 392), (424, 392), (512, 518)), primary, 82.0)
    draw_curve(draw, ((512, 518), (600, 644), (736, 644), (872, 412)), soft, 82.0)
    # Luminous tip node
    draw_circle(draw, 872, 412, 32.0, fill=white)


def draw_orbital_pulse(draw: ImageDraw.ImageDraw, primary, soft, white) -> None:
    """2. Orbital Pulse — concentric optical rings around a glowing core."""
    outer_dim = (primary[0], primary[1], primary[2], round(primary[3] * 0.26))
    mid_dim = (primary[0], primary[1], primary[2], round(primary[3] * 0.50))
    halo = (primary[0], primary[1], primary[2], round(primary[3] * 0.24))

    draw_circle(draw, 512, 512, 336, outline=outer_dim, width=26)
    draw_arc(draw, 512, 512, 336, -90, -24, soft, 34)
    draw_circle(draw, 512, 512, 224, outline=mid_dim, width=34)
    draw_arc(draw, 512, 512, 224, 180, 270, soft, 38)
    draw_circle(draw, 512, 512, 128, fill=halo)
    draw_circle(draw, 512, 512, 78, fill=primary)
    draw_circle(draw, 512, 512, 30, fill=white)


def draw_fibre_bolt(draw: ImageDraw.ImageDraw, primary, soft, white) -> None:
    """3. Fibre Bolt — sculpted lightning bolt flanked by signal arcs."""
    arc_col = (primary[0], primary[1], primary[2], round(primary[3] * 0.38))
    draw_arc(draw, 512, 512, 316, 146, 214, arc_col, 34)
    draw_arc(draw, 512, 512, 316, -34, 34, arc_col, 34)

    bolt_pts = [
        (556, 178),
        (326, 542),
        (492, 542),
        (456, 846),
        (698, 474),
        (530, 474),
    ]
    scaled = [(round(x * SCALE), round(y * SCALE)) for x, y in bolt_pts]
    draw.polygon(scaled, fill=primary)
    # Crisp inner highlight facet
    highlight = [
        (548, 210),
        (366, 520),
        (510, 520),
        (548, 210),
    ]
    draw.polygon(
        [(round(x * SCALE), round(y * SCALE)) for x, y in highlight],
        fill=(soft[0], soft[1], soft[2], round(soft[3] * 0.55)),
    )
    # Subtle rim
    draw_polyline(draw, bolt_pts + [bolt_pts[0]], (white[0], white[1], white[2], round(white[3] * 0.25)), 10, caps=False)


def draw_fibre_prism(draw: ImageDraw.ImageDraw, primary, soft, white) -> None:
    """4. Fibre Prism — sculpted hexagonal glass prism with optical core."""
    def hex_pts(radius: float) -> list[tuple[float, float]]:
        pts = []
        for idx in range(6):
            angle = math.radians(-90 + idx * 60)
            pts.append((512 + math.cos(angle) * radius, 512 + math.sin(angle) * radius))
        return pts

    outer = hex_pts(350)
    inner = hex_pts(222)
    draw.polygon(
        [(round(x * SCALE), round(y * SCALE)) for x, y in outer],
        fill=(primary[0], primary[1], primary[2], round(primary[3] * 0.14)),
    )
    draw_polyline(draw, outer + [outer[0]], primary, 42, caps=True)

    draw.polygon(
        [(round(x * SCALE), round(y * SCALE)) for x, y in inner],
        fill=(primary[0], primary[1], primary[2], round(primary[3] * 0.22)),
    )
    draw_polyline(draw, inner + [inner[0]], soft, 24, caps=True)

    # Three isometric prism struts
    for idx in (0, 2, 4):
        draw_polyline(draw, [outer[idx], inner[idx]], soft, 24, caps=True)

    draw_circle(draw, 512, 512, 88, fill=primary)
    draw_circle(draw, 512, 512, 34, fill=white)


def draw_infinity_link(draw: ImageDraw.ImageDraw, primary, soft, _white) -> None:
    """5. Infinity Link — two cleanly interlocking luminous fibre loops."""
    cy = 512.0
    radius = 114.0
    stroke = 64.0
    gap = stroke + 28.0
    clear = (0, 0, 0, 0)

    def draw_link(left_cx: float, right_cx: float, color: tuple[int, int, int, int]) -> None:
        x = left_cx - radius - stroke / 2
        y = cy - radius - stroke / 2
        w = (right_cx - left_cx) + 2 * radius + stroke
        h = 2 * radius + stroke
        draw_pill_outline(draw, x, y, w, h, color, stroke)

    # 1. Full left loop
    draw_link(304.0, 452.0, primary)
    # 2. Knockout gap at bottom crossing (right loop passes over left)
    draw_arc(draw, 572.0, cy, radius, 108.0, 136.0, clear, gap)
    # 3. Full right loop
    draw_link(572.0, 720.0, soft)
    # 4. Knockout gap at top crossing (left loop passes over right)
    draw_arc(draw, 452.0, cy, radius, -72.0, -44.0, clear, gap)
    # 5. Redraw left loop top-right overpass
    draw_arc(draw, 452.0, cy, radius, -90.0, -14.0, primary, stroke)


def make_artwork(kind: str, draw: ImageDraw.ImageDraw, primary, soft, white) -> None:
    if kind == "classic":
        draw_classic_wifi(draw, primary, soft, white)
    elif kind == "prism_wave":
        draw_prism_wave(draw, primary, soft, white)
    elif kind == "orbital_pulse":
        draw_orbital_pulse(draw, primary, soft, white)
    elif kind == "fibre_bolt":
        draw_fibre_bolt(draw, primary, soft, white)
    elif kind == "fibre_prism":
        draw_fibre_prism(draw, primary, soft, white)
    elif kind == "infinity_link":
        draw_infinity_link(draw, primary, soft, white)
    else:
        raise ValueError(f"Unknown icon artwork: {kind}")


def render_icon(kind: str, primary_hex: str, soft_hex: str, appearance: str) -> Image.Image:
    image = make_background(kind, primary_hex, appearance)
    if appearance == "tinted":
        primary = (255, 255, 255, 255)
        soft = (255, 255, 255, 255)
        white = (255, 255, 255, 255)
    else:
        primary = rgba(primary_hex, 255)
        soft = rgba(soft_hex, 255)
        white = (248, 250, 252, 255)

    overlay = Image.new("RGBA", image.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    make_artwork(kind, draw, primary, soft, white)
    composed = Image.alpha_composite(image, overlay)

    result = composed.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    if appearance == "tinted":
        tinted = Image.new("RGBA", (SIZE, SIZE), (255, 255, 255, 0))
        tinted.putalpha(result.getchannel("A"))
        return tinted
    return result.convert("RGB")


def save_icon_set(
    set_name: str,
    light_primary: str,
    dark_primary: str,
    soft_accent: str,
    artwork: str,
) -> None:
    folder = ROOT / f"{set_name}.appiconset"
    folder.mkdir(parents=True, exist_ok=True)
    entries = []
    variants = (
        (f"{set_name}.png", "any"),
        (f"{set_name}-Dark.png", "dark"),
        (f"{set_name}-Tinted.png", "tinted"),
    )
    for filename, appearance in variants:
        primary = dark_primary if appearance == "dark" else light_primary
        render_icon(artwork, primary, soft_accent, appearance).save(
            folder / filename, format="PNG", optimize=True
        )
        image_entry = {
            "filename": filename,
            "idiom": "universal",
            "platform": "ios",
            "size": "1024x1024",
        }
        if appearance != "any":
            image_entry["appearances"] = [{"appearance": "luminosity", "value": appearance}]
        entries.append(image_entry)

    (folder / "Contents.json").write_text(
        json.dumps({"images": entries, "info": {"author": "xcode", "version": 1}}, indent=2) + "\n",
        encoding="utf-8",
    )


def main() -> None:
    # 1. Fixed Primary AppIcon (Classic Wi-Fi)
    save_icon_set("AppIcon", "#22D3EE", "#38BDF8", "#67E8F9", "classic")

    # 2. Five replacement alternate designs (base set + all 8 Logo Color variants)
    default_light, default_dark, default_soft = LOGO_COLORS["Cyan"]
    for design_name, artwork in DESIGNS.items():
        save_icon_set(design_name, default_light, default_dark, default_soft, artwork)
        for color_name, (light_accent, dark_accent, soft_accent) in LOGO_COLORS.items():
            set_name = f"{design_name}{color_name}"
            save_icon_set(set_name, light_accent, dark_accent, soft_accent, artwork)


if __name__ == "__main__":
    main()
