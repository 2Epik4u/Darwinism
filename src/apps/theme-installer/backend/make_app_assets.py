"""Populate <theme_output>/app-assets/ from an unpacked macOS installer root
and the theme's already-generated images/ directory.

Zero Apple assets are shipped in the Darwinism repository; every icon and
caption button placed into app-assets/ is derived directly from the user's
own macOS installer when the Theme Installer runs.
"""

from __future__ import annotations

import shutil
from io import BytesIO
from pathlib import Path
from typing import Callable

from PIL import Image

ICNS_PNG_TYPES: dict[bytes, int] = {
    b"icp4": 16,
    b"icp5": 32,
    b"icp6": 64,
    b"ic07": 128,
    b"ic08": 256,
    b"ic09": 512,
    b"ic10": 1024,
    b"ic11": 32,
    b"ic12": 64,
    b"ic13": 256,
    b"ic14": 512,
}


def extract_icns_image(icns_path: Path, wanted_size: int = 128) -> Image.Image | None:
    """Reads the closest PNG element >= wanted_size from an .icns file."""
    if not icns_path.is_file():
        return None
    data = icns_path.read_bytes()
    best: bytes | None = None
    best_size = 0
    pos = 8
    while pos + 8 <= len(data):
        kind = data[pos:pos + 4]
        length = int.from_bytes(data[pos + 4:pos + 8], "big")
        if length < 8:
            break
        payload = data[pos + 8:pos + length]
        sz = ICNS_PNG_TYPES.get(kind, 0)
        if sz and payload.startswith(b"\x89PNG\r\n\x1a\n"):
            if sz >= wanted_size and (best is None or sz < best_size):
                best = payload
                best_size = sz
            elif best is None or sz > best_size:
                best = payload
                best_size = sz
        pos += length
    if best is not None:
        return Image.open(BytesIO(best)).convert("RGBA")
    return None

CORETYPES_RESOURCES = "System/Library/CoreServices/CoreTypes.bundle/Contents/Resources"

FOLDER_ICNS: dict[str, str] = {
    "applications": "ApplicationsFolderIcon.icns",
    "desktop": "DesktopFolderIcon.icns",
    "documents": "DocumentsFolderIcon.icns",
    "downloads": "DownloadsFolder.icns",
    "generic": "GenericFolderIcon.icns",
    "home": "HomeFolderIcon.icns",
    "library": "LibraryFolderIcon.icns",
    "movies": "MovieFolderIcon.icns",
    "music": "MusicFolderIcon.icns",
    "pictures": "PicturesFolderIcon.icns",
    "public": "PublicFolderIcon.icns",
    "sites": "SitesFolderIcon.icns",
    "utilities": "UtilitiesFolder.icns",
}

SIDEBAR_ICNS: dict[str, str] = {
    "airdrop": "SidebarAirDrop.icns",
    "applications": "SidebarApplicationsFolder.icns",
    "computer": "SidebariMac.icns",
    "desktop": "SidebarDesktopFolder.icns",
    "disc": "SidebarOpticalDisk.icns",
    "display": "SidebarDisplay.icns",
    "documents": "SidebarDocumentsFolder.icns",
    "downloads": "SidebarDownloadsFolder.icns",
    "eject": "EjectMediaIcon.icns",
    "folder": "SidebarGenericFolder.icns",
    "home": "SidebarHomeFolder.icns",
    "movies": "SidebarMoviesFolder.icns",
    "music": "SidebarMusicFolder.icns",
    "network": "SidebarNetwork.icns",
    "pictures": "SidebarPicturesFolder.icns",
    "recents": "SidebarRecents.icns",
    "smartfolder": "SidebarSmartFolder.icns",
    "timemachine": "SidebarTimeMachine.icns",
    "trash": "SidebarTrash.icns",
    "utilities": "SidebarUtilitiesFolder.icns",
    "disk": "SidebarInternalDisk.icns",
    "externaldisk": "SidebarExternalDisk.icns",
}


def _tint_dark_glyph(src: Path, dst: Path) -> None:
    """Writes a light-tinted copy of a monochrome dark glyph for dark titlebars."""
    img = Image.open(src).convert("RGBA")
    px = img.load()
    for y in range(img.height):
        for x in range(img.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            lum = (r * 299 + g * 587 + b * 114) // 1000
            if lum > 200:
                px[x, y] = (0, 0, 0, a * 3 // 5)
            else:
                px[x, y] = (196, 196, 196, a)
    img.save(dst, "PNG")


def _copy_caption_buttons(images_dir: Path, app_assets: Path, is_dark: bool) -> int:
    """Copies generated traffic-light and fullscreen PNGs into app-assets/{aqua,finder,messages}/caption/."""
    count = 0
    patterns = ("close-*.png", "minimize-*.png", "maximize-*.png", "fullscreen-*.png")
    sources: list[Path] = []
    for pat in patterns:
        sources.extend(sorted(images_dir.glob(pat)))
    if not sources:
        return 0
    fs_1x = images_dir / "fullscreen-normal.png"
    fs_2x = images_dir / "fullscreen-normal@2x.png"
    for target in ("aqua", "finder", "messages"):
        dest = app_assets / target / "caption"
        dest.mkdir(parents=True, exist_ok=True)
        dest_dark = dest / "dark"
        if is_dark or fs_1x.is_file() or fs_2x.is_file():
            dest_dark.mkdir(parents=True, exist_ok=True)
        for src in sources:
            shutil.copy2(src, dest / src.name)
            count += 1
            if is_dark:
                shutil.copy2(src, dest_dark / src.name)
                count += 1
        for src, alias in ((fs_1x, "fullscreen.png"), (fs_2x, "fullscreen@2x.png")):
            if src.is_file():
                shutil.copy2(src, dest / alias)
                count += 1
                _tint_dark_glyph(src, dest_dark / alias)
                count += 1
    return count


def _extract_folder_icons(
    root: Path,
    app_assets: Path,
    prefix: str,
    extract_icns_fn: Callable[[Path, int], Image.Image | None],
) -> int:
    """Extracts Finder folder icons (1x 128px + @2x 256px) from CoreTypes.bundle."""
    count = 0
    core_dir = root / CORETYPES_RESOURCES
    if not core_dir.is_dir():
        return 0
    dest = app_assets / "finder" / "art"
    dest.mkdir(parents=True, exist_ok=True)
    for name, icns_name in FOLDER_ICNS.items():
        icns = core_dir / icns_name
        if not icns.is_file():
            continue
        img2 = extract_icns_fn(icns, 256)
        if img2 is None:
            continue
        if img2.size != (256, 256):
            img2 = img2.resize((256, 256), Image.LANCZOS)
        img1 = img2.resize((128, 128), Image.LANCZOS)
        for p in (prefix,):
            img1.save(dest / f"{p}-folder-{name}.png", "PNG")
            img2.save(dest / f"{p}-folder-{name}@2x.png", "PNG")
            count += 2
    return count


def _extract_sidebar_icons(
    root: Path,
    app_assets: Path,
    prefix: str,
    extract_icns_fn: Callable[[Path, int], Image.Image | None],
) -> int:
    """Extracts Finder sidebar template glyphs (1x 16px + @2x 32px) from CoreTypes.bundle."""
    count = 0
    core_dir = root / CORETYPES_RESOURCES
    if not core_dir.is_dir():
        return 0
    dest = app_assets / "finder" / "sidebar"
    dest.mkdir(parents=True, exist_ok=True)
    for name, icns_name in SIDEBAR_ICNS.items():
        icns = core_dir / icns_name
        if not icns.is_file():
            continue
        img2 = extract_icns_fn(icns, 32)
        if img2 is None:
            continue
        if img2.size != (32, 32):
            img2 = img2.resize((32, 32), Image.LANCZOS)
        img1 = img2.resize((16, 16), Image.LANCZOS)
        # Write both unprefixed (Sea Lion / fallback) and moj-prefixed (Mojave)
        out_name = f"{prefix}-{name}" if prefix == "moj" else name
        img1.save(dest / f"{out_name}.png", "PNG")
        img2.save(dest / f"{out_name}@2x.png", "PNG")
        count += 2
        if prefix == "moj" and not (dest / f"{name}.png").exists():
            img1.save(dest / f"{name}.png", "PNG")
            img2.save(dest / f"{name}@2x.png", "PNG")
            count += 2
    return count


def _mirror_generated_app_art(images_dir: Path, app_assets: Path) -> int:
    """Copies any toolbar/app PNGs already extracted under images/apps/ into app-assets/."""
    apps_dir = images_dir / "apps"
    if not apps_dir.is_dir():
        return 0
    count = 0
    aqua_art = app_assets / "aqua" / "art"
    aqua_art.mkdir(parents=True, exist_ok=True)
    for src in sorted(apps_dir.glob("*.png")):
        shutil.copy2(src, aqua_art / src.name)
        count += 1
    return count


def populate_app_assets(
    root: Path,
    images_dir: Path,
    output_dir: Path,
    *,
    design_prefix: str,
    is_dark: bool,
    extract_icns_fn: Callable[[Path, int], Image.Image | None] | None = None,
) -> int:
    """Populates <output_dir>/app-assets/ directly from the unpacked installer root
    and already-generated theme images/. Returns the total number of files written.
    """
    if extract_icns_fn is None:
        extract_icns_fn = extract_icns_image
    app_assets = output_dir / "app-assets"
    app_assets.mkdir(parents=True, exist_ok=True)
    total = 0
    total += _copy_caption_buttons(images_dir, app_assets, is_dark)
    total += _extract_folder_icons(root, app_assets, design_prefix, extract_icns_fn)
    total += _extract_sidebar_icons(root, app_assets, design_prefix, extract_icns_fn)
    total += _mirror_generated_app_art(images_dir, app_assets)
    return total
