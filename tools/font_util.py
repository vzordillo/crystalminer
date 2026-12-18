"""Cross-platform DejaVu TrueType font discovery for offline asset generators.

Resolution order:
1. Explicit ``font_dir`` argument (e.g. from ``--font-dir <dir>`` on CLI).
2. ``CRYSTALMINER_FONT_DIR`` environment variable.
3. Standard DejaVu installation directories across Debian/Ubuntu, Fedora/RHEL/
   Arch/Alpine, macOS (Homebrew, system, and user font folders), and Windows.
"""

import os
import sys

DEFAULT_FONT_DIRS = (
    "/usr/share/fonts/truetype/dejavu",
    "/usr/share/fonts/dejavu-sans-fonts",
    "/usr/share/fonts/dejavu-sans-mono-fonts",
    "/usr/share/fonts/dejavu",
    "/usr/share/fonts/TTF",
    "/opt/homebrew/share/fonts",
    "/usr/local/share/fonts",
    os.path.expanduser("~/Library/Fonts"),
    "/Library/Fonts",
    "C:/Windows/Fonts",
)


def pop_font_dir_arg(argv=None):
    """Extract and remove ``--font-dir <dir>`` or ``--font-dir=<dir>`` from argv."""
    args = sys.argv if argv is None else argv
    font_dir = None
    i = 1
    while i < len(args):
        arg = args[i]
        if arg == "--font-dir":
            if i + 1 >= len(args):
                sys.exit("--font-dir requires a directory path")
            font_dir = args[i + 1]
            del args[i:i + 2]
        elif arg.startswith("--font-dir="):
            font_dir = arg.split("=", 1)[1]
            del args[i]
        else:
            i += 1
    return font_dir


def find_font_dir(required_files=("DejaVuSans.ttf",), font_dir=None):
    """Return the first directory containing all ``required_files``, or None."""
    explicit = font_dir or os.environ.get("CRYSTALMINER_FONT_DIR")
    candidates = [os.path.expanduser(explicit)] if explicit else list(DEFAULT_FONT_DIRS)
    for directory in candidates:
        if all(os.path.isfile(os.path.join(directory, name)) for name in required_files):
            return directory
    return None


def resolve_font(filename, font_dir=None):
    """Return an existing path to ``filename`` or exit with installation guidance."""
    explicit = font_dir or os.environ.get("CRYSTALMINER_FONT_DIR")
    if explicit:
        candidate = os.path.join(os.path.expanduser(explicit), filename)
        if os.path.isfile(candidate):
            return candidate
        sys.exit(f"{filename} not found in {explicit} (from --font-dir / CRYSTALMINER_FONT_DIR)")

    for directory in DEFAULT_FONT_DIRS:
        candidate = os.path.join(directory, filename)
        if os.path.isfile(candidate):
            return candidate

    sys.exit(
        f"{filename} not found in standard font directories; install DejaVu fonts "
        "(e.g. apt install fonts-dejavu-core, or brew install --cask font-dejavu) "
        "or pass --font-dir /path/to/dejavu (or set CRYSTALMINER_FONT_DIR)."
    )
