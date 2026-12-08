"""Limpieza de las descripciones de Veritrade antes de buscar en ellas."""

import re
import unicodedata

# Letras, números, puntuación y símbolos se quedan; los caracteres de control,
# nulos y de formato del Excel se vuelven espacios.
_INVISIBLE_CATEGORIES = frozenset({"Cc", "Cf", "Cs", "Co", "Cn"})
_COMBINING_MARK = "Mn"
_WHITESPACE = re.compile(r"\s+")
_WORD = re.compile(r"[a-z0-9]+")


def normalize(text: str) -> str:
    """Devuelve el texto sin tildes, en minúsculas y con un solo espacio.

    Coincide con el `match_key` de Rails (`I18n.transliterate(name).downcase.squish`):
    así las palabras de una regla se comparan igual en los dos lados.
    """
    visible = "".join(
        " " if unicodedata.category(char) in _INVISIBLE_CATEGORIES else char
        for char in text
    )
    decomposed = unicodedata.normalize("NFKD", visible)
    without_accents = "".join(
        char for char in decomposed if unicodedata.category(char) != _COMBINING_MARK
    )
    return _WHITESPACE.sub(" ", without_accents.lower()).strip()


def words(normalized_text: str) -> tuple[str, ...]:
    """Las palabras de un texto ya normalizado; la puntuación las separa."""
    return tuple(_WORD.findall(normalized_text))
