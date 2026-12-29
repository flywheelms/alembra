"""Text from documents a user adds to a turn (D92): a PDF's text, read here
because the client has no PDF reader that runs on both the desktop and the
web. Nothing leaves this machine, so it works under Offline Lock."""

import io

from pypdf import PdfReader
from pypdf.errors import PdfReadError

#: The largest PDF read, in bytes.
MAX_PDF_BYTES = 20 * 1024 * 1024


class DocumentError(Exception):
    """The document cannot be read, in words for the user."""


def pdf_text(data: bytes) -> dict[str, object]:
    """A PDF's text, page by page with a blank line between pages, and its
    page count. A password-protected PDF, or one that is not a PDF, raises
    [DocumentError]."""
    try:
        reader = PdfReader(io.BytesIO(data))
        if reader.is_encrypted and not reader.decrypt(""):
            raise DocumentError("It is protected with a password.")
        pages = [(page.extract_text() or "").strip() for page in reader.pages]
    except DocumentError:
        raise
    except (PdfReadError, ValueError, KeyError, TypeError) as e:
        raise DocumentError(f"It could not be read as a PDF ({e}).") from e
    return {"text": "\n\n".join(p for p in pages if p), "pages": len(pages)}
