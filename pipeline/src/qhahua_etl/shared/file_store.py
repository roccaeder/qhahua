"""Acceso a los archivos que Rails guarda con Active Storage.

En desarrollo Rails usa el servicio Disk (carpeta storage/ del repo). R2 llega
con el despliegue: será otra clase que cumpla FileStore, sin tocar los handlers.
"""

import shutil
from collections.abc import Iterator
from contextlib import AbstractContextManager, contextmanager
from pathlib import Path
from typing import Protocol

from qhahua_etl.shared.errors import PermanentError


class MissingFile(PermanentError):
    pass


class FileStore(Protocol):
    def local_path(self, key: str) -> AbstractContextManager[Path]:
        """Ruta local del archivo mientras dura el bloque `with`.

        Lanza MissingFile si no existe.
        """
        ...

    def store(self, key: str, source: Path) -> None:
        """Guarda una copia de `source` con esa clave (lo que Rails luego sirve)."""
        ...


class DiskFileStore:
    """Lee la carpeta del servicio Disk de Active Storage."""

    def __init__(self, root: Path) -> None:
        self._root = root

    @contextmanager
    def local_path(self, key: str) -> Iterator[Path]:
        path = self._path(key)
        if not path.is_file():
            raise MissingFile(f"No se encontró el archivo subido ({key})")
        yield path

    def store(self, key: str, source: Path) -> None:
        path = self._path(key)
        path.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, path)

    def _path(self, key: str) -> Path:
        # Active Storage reparte los archivos en carpetas con las 4 primeras
        # letras de la clave: ab/cd/abcd….
        return self._root / key[0:2] / key[2:4] / key
