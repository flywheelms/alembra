"""The Alembra Gateway and, in device mode, the Local Model Gateway (D41)."""

try:
    # Written by packaging/build.py from the release's git tag, so the Local
    # Model Gateway and the client it ships with share one version number.
    from ._build import VERSION as __version__
except ImportError:  # a source checkout
    __version__ = "0.1.0"
