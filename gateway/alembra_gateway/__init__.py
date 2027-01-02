"""The Alembra Gateway and, in device mode, the Local Model Gateway (D41)."""

try:
    # Written by packaging/build.py from the release's git tag, so the Local
    # Model Gateway and the client it ships with share one version number.
    from ._build import VERSION as __version__
except ImportError:  # a source checkout
    __version__ = "0.1.0"

#: The interface this Local Model Gateway offers the client, reported by
#: `GET /api/v1/device` as `api`. Raise it whenever the client comes to need a
#: route or field an older Local Model Gateway lacks, and raise
#: `localModelGatewayApi` in app/lib/version.dart with it: the client then
#: tells the user that the Local Model Gateway is out of date and how to
#: update it, instead of failing on the missing route. A Local Model Gateway
#: that reports none is older than level 1.
#:
#: 1: chat (`POST /api/v1/device/models/{name}/chat`, step C2).
#: 2: images in chat messages, PDF text (`POST /api/v1/device/documents/text`)
#:    and each model's capabilities (D92).
#: 3: hosted models reached per model: provider keys, routes and chat
#:    (`/api/v1/device/providers`, `/api/v1/device/hosted/…`, D124).
API = 3
