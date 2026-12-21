"""Brings the Recommended list bundled in the Local Model Gateway up to date
before packaging (CI/CD, every build and every release).

The list a build bundles is `alembra_gateway/data/recommended.json` at the
commit being built. The one published on alembra.org follows main, so a
release tagged on an older commit, or a list changed since, would otherwise
ship a stale fallback. This downloads the published list and, when its
`version` is higher and it is valid, writes it over the bundled file. When
alembra.org cannot be reached the bundled file is kept, with a warning: a
release is not held up for it, and the Gateway downloads the list itself.

    python packaging/refresh_recommended.py
"""

from __future__ import annotations

import json
import sys
import urllib.request
from collections.abc import Callable
from pathlib import Path

from alembra_gateway.recommended import URL, valid

TARGET = Path(__file__).resolve().parent.parent / "alembra_gateway" / "data" / "recommended.json"


def _download() -> bytes:
    with urllib.request.urlopen(URL, timeout=20) as r:  # noqa: S310 (a fixed https address)
        return r.read()


def refresh(target: Path = TARGET, download: Callable[[], bytes] = _download) -> tuple[bool, str]:
    """Writes the published list over [target] when it is newer. Returns
    whether it did, and what happened, in words for the build log."""
    bundled = json.loads(target.read_text(encoding="utf-8"))
    try:
        published = json.loads(download())
    except (OSError, ValueError) as e:
        return (
            False,
            f"warning: the published Recommended list could not be read ({e}); bundling version {bundled['version']}",
        )
    if valid(published) is None:
        return False, f"warning: the published Recommended list is not valid; bundling version {bundled['version']}"
    if published["version"] <= bundled["version"]:
        return False, f"The bundled Recommended list (version {bundled['version']}) is up to date"
    # The published file is this repository's own file from main, so it is
    # written as published, comment and all.
    target.write_text(json.dumps(published, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return True, f"Bundling the published Recommended list: version {bundled['version']} to {published['version']}"


def main() -> int:
    _, message = refresh()
    # GitHub Actions shows `::warning::` lines on the run's summary.
    print(f"::warning::{message.removeprefix('warning: ')}" if message.startswith("warning: ") else message)
    return 0


if __name__ == "__main__":
    sys.exit(main())
