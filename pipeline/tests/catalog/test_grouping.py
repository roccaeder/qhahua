import pytest

from qhahua_etl.catalog import Brand, Catalog, Family, Method, ReviewReason, Rule
from qhahua_etl.catalog.grouping import Group, group_descriptions, word_key

EMPTY_CATALOG = Catalog((), (), ())

ALIGNERS = [
    "ALINEADOR DENTAL, TRANSPARENTE, KIT INICIAL 20 UND",
    "ALINEADOR DENTAL, TRANSPARENTE, KIT REFUERZO",
    "ALINEADOR DENTAL, S/M, ETAPA 3",
]
BOXES = [
    "CAJA ORGANIZADORA, PLASTICO, 30 LTS",
    "CAJA ORGANIZADORA, AZUL, 12 LTS",
]
CRATES = [
    "JABA DE TRANSPORTE, PARA FRUTA",
    "JABA DE TRANSPORTE, APILABLE",
]


def labels_of(groups: dict[str, Group], descriptions: list[str]) -> set[str]:
    return {groups[text].label for text in descriptions}


def test_every_description_gets_a_group() -> None:
    descriptions = [*ALIGNERS, *BOXES, "", "COD: AB6000", "S/M"]

    groups = group_descriptions(descriptions, EMPTY_CATALOG)

    assert set(groups) == set(descriptions)


def test_a_product_missing_from_the_catalog_forms_its_own_group() -> None:
    groups = group_descriptions([*ALIGNERS, *BOXES, *CRATES], EMPTY_CATALOG)

    assert len(labels_of(groups, ALIGNERS)) == 1
    assert len(labels_of(groups, BOXES)) == 1
    assert len(labels_of(groups, CRATES)) == 1
    assert labels_of(groups, ALIGNERS).isdisjoint(labels_of(groups, BOXES))


def test_the_name_is_made_of_its_main_words() -> None:
    groups = group_descriptions([*ALIGNERS, *BOXES], EMPTY_CATALOG)

    assert set(groups[ALIGNERS[0]].label.split()) == {"alineador", "dental"}


def test_only_the_text_before_the_first_comma_decides() -> None:
    same_product = ["VASO CON TAPA, PARA FRUTA", "VASO CON TAPA, MODELO X9, ROJO"]

    groups = group_descriptions([*same_product, *BOXES], EMPTY_CATALOG)

    assert len(labels_of(groups, same_product)) == 1


def test_brands_codes_and_colors_do_not_separate_a_product() -> None:
    catalog = Catalog((), (), (Brand(1, "Wayra"),))
    descriptions = ["TERMO WAYRA AZUL AB500, ACERO", "TERMO NEGRO, ACERO"]

    groups = group_descriptions([*descriptions, *BOXES], catalog)

    assert len(labels_of(groups, descriptions)) == 1


def test_a_text_without_useful_words_before_the_comma_uses_the_whole_text() -> None:
    descriptions = ["AB-6000, CAJA ORGANIZADORA", *BOXES]

    groups = group_descriptions(descriptions, EMPTY_CATALOG)

    assert len(labels_of(groups, descriptions)) == 1


def test_the_grouping_threshold_is_configurable() -> None:
    descriptions = ["CAJA ORGANIZADORA", "CAJA ORGANIZADORA CON RUEDAS"]

    strict = group_descriptions(descriptions, EMPTY_CATALOG, group_similarity=0.99)
    loose = group_descriptions(descriptions, EMPTY_CATALOG, group_similarity=0.3)

    assert len(labels_of(strict, descriptions)) == 2
    assert len(labels_of(loose, descriptions)) == 1


def test_two_groups_never_share_a_name() -> None:
    descriptions = ["CAJA ORGANIZADORA", "CAJA ORGANIZADORA CON RUEDAS"]

    groups = group_descriptions(descriptions, EMPTY_CATALOG, group_similarity=0.99)

    assert len({group.label for group in groups.values()}) == 2


@pytest.mark.parametrize(
    ("plural", "singular"),
    [
        ("envases", "envase"),
        ("cajas", "caja"),
        ("contenedores", "contenedor"),
        ("tapones", "tapon"),
        ("descartables", "descartable"),
        ("bandejas", "bandeja"),
    ],
)
def test_singular_and_plural_compare_the_same(plural: str, singular: str) -> None:
    assert word_key(plural) == word_key(singular)


@pytest.mark.parametrize("word", ["virus", "express", "chasis", "mes", "tres"])
def test_words_that_are_not_plurals_stay_as_they_are(word: str) -> None:
    assert word_key(word) == word


def test_singular_and_plural_fall_in_the_same_group() -> None:
    descriptions = ["ENVASES DESCARTABLES, PARA COMIDA", "ENVASE DESCARTABLE, 500ML"]

    groups = group_descriptions([*descriptions, *ALIGNERS], EMPTY_CATALOG)

    assert len(labels_of(groups, descriptions)) == 1


def test_the_name_uses_the_original_word_not_the_compared_form() -> None:
    descriptions = ["DESCARTABLES ENVASES", "DESCARTABLES ENVASES X", "DESCARTABLE"]

    groups = group_descriptions(descriptions, EMPTY_CATALOG)

    assert "descartables" in groups[descriptions[0]].label.split()


def test_written_measures_and_plastic_do_not_separate_or_name_a_group() -> None:
    descriptions = [
        "CAJA ORGANIZADORA 30 LTS, TAPA",
        "CAJA ORGANIZADORA, TAPA",
        "CAJAS ORGANIZADORAS PLASTICAS 500 GRAMOS",
    ]

    groups = group_descriptions([*descriptions, *ALIGNERS], EMPTY_CATALOG)

    assert len(labels_of(groups, descriptions)) == 1
    assert not {"lts", "gramos", "plasticas"} & set(
        groups[descriptions[0]].label.split()
    )


class TestAgainstTheCatalog:
    BOX = 10
    CRATE = 20
    catalog = Catalog(
        rules=(Rule("caja organizadora", BOX),),
        materials=(),
        brands=(),
        families=(Family(BOX, "Caja organizadora"), Family(CRATE, "Jaba agricola")),
    )

    def test_a_group_like_an_existing_family_gets_it(self) -> None:
        groups = group_descriptions([*BOXES, *ALIGNERS], self.catalog)

        box = groups[BOXES[0]]
        assert box.family_id == self.BOX
        assert box.similarity is not None and box.similarity >= 0.5

    def test_it_is_assigned_only_above_the_assign_threshold(self) -> None:
        assigned = group_descriptions(
            BOXES, self.catalog, suggest_similarity=0.0, assign_similarity=0.0
        )
        suggested = group_descriptions(
            BOXES, self.catalog, suggest_similarity=0.0, assign_similarity=1.01
        )

        assert assigned[BOXES[0]].assigned
        assert not suggested[BOXES[0]].assigned
        assert suggested[BOXES[0]].family_id == self.BOX

    def test_a_new_group_is_never_assigned(self) -> None:
        groups = group_descriptions(ALIGNERS, self.catalog)

        aligner = groups[ALIGNERS[0]]
        assert aligner.family_id is None
        assert not aligner.assigned

    def test_without_families_every_group_is_new(self) -> None:
        groups = group_descriptions(BOXES, EMPTY_CATALOG)

        assert groups[BOXES[0]] == Group(
            groups[BOXES[0]].label, None, None, assigned=False
        )


class TestClassification:
    def test_an_assigned_group_needs_no_review(self) -> None:
        classification = Group("caja", 10, 0.95, assigned=True).classification()

        assert classification.product_family_id == 10
        assert classification.method is Method.GROUP
        assert classification.review_reason is None

    def test_a_suggested_family_goes_to_review_as_a_candidate(self) -> None:
        classification = Group("caja", 10, 0.6, assigned=False).classification()

        assert classification.product_family_id is None
        assert classification.review_reason is ReviewReason.SUGGESTED
        assert classification.candidate_family_ids == frozenset({10})

    def test_a_new_group_stays_unclassified(self) -> None:
        classification = Group("alineador", None, None, assigned=False).classification()

        assert classification.product_family_id is None
        assert classification.method is Method.GROUP
        assert classification.review_reason is ReviewReason.UNCLASSIFIED
