from pathlib import Path

import pytest

from qhahua_etl.shared.errors import PermanentError
from qhahua_etl.shared.file_store import DiskFileStore, FileStore, MissingFile


def test_finds_the_file_where_active_storage_disk_saves_it(tmp_path: Path) -> None:
    saved = tmp_path / "ab" / "cd" / "abcdef123"
    saved.parent.mkdir(parents=True)
    saved.write_bytes(b"excel")
    store: FileStore = DiskFileStore(tmp_path)

    with store.local_path("abcdef123") as path:
        assert path.read_bytes() == b"excel"


def test_a_missing_file_is_a_permanent_error(tmp_path: Path) -> None:
    with (
        pytest.raises(MissingFile, match="abcdef123"),
        DiskFileStore(tmp_path).local_path("abcdef123"),
    ):
        pass

    assert issubclass(MissingFile, PermanentError)
