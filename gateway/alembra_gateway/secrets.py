"""The Local Model Gateway's secret store (step B5, G6, D45): the operating
system's credential store through `keyring` (Secret Service on Linux,
Keychain on macOS, Credential Manager on Windows), or, where there is none,
a file only this user can read. Secrets are never sent back to the client."""

from __future__ import annotations

import os
import stat
from pathlib import Path
from typing import Protocol

SERVICE = "alembra-local-model-gateway"


class SecretStore(Protocol):
    name: str

    def get(self, key: str) -> str | None: ...
    def set(self, key: str, value: str) -> None: ...
    def delete(self, key: str) -> None: ...


class MemoryStore:
    """For tests."""

    name = "memory"

    def __init__(self) -> None:
        self.values: dict[str, str] = {}

    def get(self, key: str) -> str | None:
        return self.values.get(key)

    def set(self, key: str, value: str) -> None:
        self.values[key] = value

    def delete(self, key: str) -> None:
        self.values.pop(key, None)


class KeyringStore:
    def __init__(self) -> None:
        import keyring

        self._keyring = keyring
        self.name = type(keyring.get_keyring()).__module__.rsplit(".", 1)[-1]

    def get(self, key: str) -> str | None:
        return self._keyring.get_password(SERVICE, key)

    def set(self, key: str, value: str) -> None:
        self._keyring.set_password(SERVICE, key, value)

    def delete(self, key: str) -> None:
        import keyring.errors

        try:
            self._keyring.delete_password(SERVICE, key)
        except keyring.errors.PasswordDeleteError:
            pass


class FileStore:
    """A folder only this user can open, one file per secret, readable and
    writable only by this user."""

    name = "file"

    def __init__(self, folder: Path) -> None:
        self.folder = folder

    def _path(self, key: str) -> Path:
        return self.folder / key

    def get(self, key: str) -> str | None:
        try:
            return self._path(key).read_text().strip() or None
        except FileNotFoundError:
            return None

    def set(self, key: str, value: str) -> None:
        self.folder.mkdir(parents=True, exist_ok=True)
        os.chmod(self.folder, stat.S_IRWXU)
        path = self._path(key)
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, stat.S_IRUSR | stat.S_IWUSR)
        with os.fdopen(fd, "w") as f:
            f.write(value)
        os.chmod(path, stat.S_IRUSR | stat.S_IWUSR)

    def delete(self, key: str) -> None:
        self._path(key).unlink(missing_ok=True)


def default_store(folder: Path) -> SecretStore:
    """The operating system's credential store when `keyring` finds a usable
    one, otherwise [FileStore] in [folder]."""
    try:
        import keyring
        from keyring.backends import fail

        backend = keyring.get_keyring()
        if not isinstance(backend, fail.Keyring) and getattr(backend, "priority", 0) > 0:
            store = KeyringStore()
            # A backend can be listed and still not work (no D-Bus session, a
            # keyring that will not open): try it once.
            store.get("probe")
            return store
    except Exception:  # noqa: BLE001 - any keyring trouble means the file store
        pass
    return FileStore(folder)
