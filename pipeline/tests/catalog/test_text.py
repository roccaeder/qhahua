import pytest

from qhahua_etl.catalog.text import normalize, words


@pytest.mark.parametrize(
    ("raw", "expected"),
    [
        # Los mismos casos que el match_key de Rails.
        ("TÉRMO", "termo"),
        ("Botella  Térmica ", "botella termica"),
        ("Cerámica", "ceramica"),
        ("Ñandú pingüino", "nandu pinguino"),
    ],
)
def test_matches_rails_match_key(raw: str, expected: str) -> None:
    assert normalize(raw) == expected


def test_turns_control_and_null_characters_into_spaces() -> None:
    assert normalize("TERMO\x00ACERO\tINOX\r\n500ML​") == "termo acero inox 500ml"


def test_keeps_punctuation_needed_to_read_numbers() -> None:
    assert normalize("VASO 1.9 LT / 1,5 L") == "vaso 1.9 lt / 1,5 l"


def test_blank_text_is_empty() -> None:
    assert normalize(" \x00 \n") == ""


def test_words_are_split_by_spaces_and_punctuation() -> None:
    assert words("termo-acero inox/negro 1.9 lt") == (
        "termo",
        "acero",
        "inox",
        "negro",
        "1",
        "9",
        "lt",
    )
