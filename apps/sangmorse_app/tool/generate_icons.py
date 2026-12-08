"""Generate Sangmorse launcher icons from the in-app brand mark.

Run from the repository root:

    python apps/sangmorse_app/tool/generate_icons.py

The script writes Android mipmaps, an adaptive-icon foreground and the Windows
`.ico` file. It only needs Pillow and keeps the source colours in sync with
`packages/ui_kit/lib/src/app_theme.dart`.
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
ANDROID = ROOT / "android" / "app" / "src" / "main" / "res"
WINDOWS = ROOT / "windows" / "runner" / "resources"
ASSETS = ROOT / "assets" / "icon"

PRIMARY = (47, 122, 102, 255)
PRIMARY_DARK = (23, 71, 59, 255)
INK = (247, 250, 248, 255)
AMBER = (232, 184, 107, 255)
BORDER = (207, 232, 220, 130)


def rounded_gradient(size: int) -> Image.Image:
    """Draws the rounded plate with a quiet vertical gradient."""
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    gradient = Image.new("RGBA", (1, size))
    for y in range(size):
        t = y / max(1, size - 1)
        colour = tuple(
            round(PRIMARY[i] * (1 - t) + PRIMARY_DARK[i] * t) for i in range(3)
        ) + (255,)
        gradient.putpixel((0, y), colour)
    gradient = gradient.resize((size, size))

    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    inset = round(size * 0.035)
    radius = round(size * 0.225)
    draw.rounded_rectangle(
        (inset, inset, size - inset, size - inset), radius=radius, fill=255
    )

    image.paste(gradient, (0, 0), mask)
    return image


def draw_signal(
    draw: ImageDraw.ImageDraw, size: int, scale: float = 1.0, offset_y: float = 0.0
) -> None:
    """Draws the dot–dash–dot signal plus the amber LED."""
    centre_y = size * (0.5 + offset_y)
    dot = size * 0.058 * scale
    dash_w = size * 0.17 * scale
    dash_h = dot * 2
    for x, w in ((0.285, None), (0.5, dash_w), (0.715, None)):
        cx = size * x
        if w is None:
            draw.ellipse((cx - dot, centre_y - dot, cx + dot, centre_y + dot), fill=INK)
        else:
            draw.rounded_rectangle(
                (cx - w / 2, centre_y - dash_h / 2, cx + w / 2, centre_y + dash_h / 2),
                radius=dash_h / 2,
                fill=INK,
            )
    led = size * 0.054 * scale
    lx, ly = size * 0.735, size * (0.705 + offset_y)
    draw.ellipse((lx - led, ly - led, lx + led, ly + led), fill=AMBER)


def master_icon(size: int = 1024) -> Image.Image:
    image = rounded_gradient(size)
    draw = ImageDraw.Draw(image)
    inset = round(size * 0.09)
    draw.rounded_rectangle(
        (inset, inset, size - inset, size - inset),
        radius=round(size * 0.17),
        outline=BORDER,
        width=max(2, round(size * 0.012)),
    )
    draw_signal(draw, size)
    return image


def foreground(size: int) -> Image.Image:
    """Adaptive foreground: transparent, signal kept in the safe zone."""
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    draw_signal(draw, size, scale=0.72)
    return image


def save_android() -> None:
    densities = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    master = master_icon()
    for folder, px in densities.items():
        target = ANDROID / folder
        target.mkdir(parents=True, exist_ok=True)
        master.resize((px, px), Image.Resampling.LANCZOS).save(target / "ic_launcher.png")

    foreground_sizes = {
        "mipmap-mdpi": 108,
        "mipmap-hdpi": 162,
        "mipmap-xhdpi": 216,
        "mipmap-xxhdpi": 324,
        "mipmap-xxxhdpi": 432,
    }
    for folder, px in foreground_sizes.items():
        target = ANDROID / folder
        target.mkdir(parents=True, exist_ok=True)
        foreground(px).save(target / "ic_launcher_foreground.png")

    launch = ANDROID / "drawable-nodpi"
    launch.mkdir(parents=True, exist_ok=True)
    master.resize((192, 192), Image.Resampling.LANCZOS).save(
        launch / "launch_mark.png"
    )


def save_windows() -> None:
    master = master_icon()
    WINDOWS.mkdir(parents=True, exist_ok=True)
    sizes = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
    master.save(WINDOWS / "app_icon.ico", sizes=sizes)


def save_assets() -> None:
    ASSETS.mkdir(parents=True, exist_ok=True)
    master_icon().save(ASSETS / "icon.png")


def main() -> None:
    save_android()
    save_windows()
    save_assets()
    print("Generated Android, Windows and asset icons.")


if __name__ == "__main__":
    main()
