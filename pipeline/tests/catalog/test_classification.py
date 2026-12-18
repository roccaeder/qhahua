from collections.abc import Sequence

import pytest

from qhahua_etl.catalog import (
    Ambiguous,
    Catalog,
    Classification,
    ClassificationStrategy,
    Classifier,
    Decision,
    Dismissed,
    Match,
    MemoryStrategy,
    Method,
    ReviewReason,
    Rule,
    RuleStrategy,
    SimilarityStrategy,
    Verdict,
)
from qhahua_etl.catalog.text import normalize, words

THERMOS = 1
FOOD_THERMOS = 2
THERMAL_BOTTLE = 3
MUG = 4
GLASS = 5
FRUIT_CONTAINER = 6

RULES = (
    Rule("termo", THERMOS),
    Rule("termo comida", FOOD_THERMOS),
    Rule("botella termica", THERMAL_BOTTLE),
    Rule("taza", MUG),
)


def words_of(description: str) -> tuple[str, ...]:
    return words(normalize(description))


class TestRuleStrategy:
    strategy = RuleStrategy(RULES)

    def classify(self, description: str) -> Verdict:
        return self.strategy.classify(words_of(description))

    def test_matches_when_every_keyword_is_present_in_any_order(self) -> None:
        assert self.classify("BOTELLA ACERO TERMICA 500ML") == Match(
            THERMAL_BOTTLE, 1.0, Method.RULE
        )

    def test_rule_with_more_words_wins(self) -> None:
        assert self.classify("TERMO PARA COMIDA 500ML") == Match(
            FOOD_THERMOS, 1.0, Method.RULE
        )

    def test_keywords_match_whole_words_only(self) -> None:
        assert self.classify("TERMOMETRO DIGITAL") is None

    def test_ignores_case_and_accents(self) -> None:
        assert self.classify("Botella Térmica") == Match(
            THERMAL_BOTTLE, 1.0, Method.RULE
        )

    def test_tie_between_different_families_is_ambiguous(self) -> None:
        assert self.classify("SET TERMO Y TAZA") == Ambiguous(
            frozenset({THERMOS, MUG}), Method.RULE
        )

    def test_tie_within_the_same_family_is_not_ambiguous(self) -> None:
        strategy = RuleStrategy([Rule("termo", THERMOS), Rule("vacuum", THERMOS)])

        assert strategy.classify(words_of("TERMO VACUUM")) == Match(
            THERMOS, 1.0, Method.RULE
        )

    def test_no_rule_no_answer(self) -> None:
        assert self.classify("HIELERA PORTATIL") is None


class TestSimilarityStrategy:
    strategy = SimilarityStrategy(RULES)

    def classify(self, description: str) -> Verdict:
        return self.strategy.classify(words_of(description))

    def test_accepts_plurals(self) -> None:
        verdict = self.classify("BOTELLAS TERMICAS SURTIDAS")

        assert isinstance(verdict, Match)
        assert verdict.product_family_id == THERMAL_BOTTLE
        assert verdict.method is Method.SIMILARITY
        assert 0.8 <= verdict.confidence < 1.0

    def test_accepts_typos(self) -> None:
        verdict = self.classify("TERMMO ACERO")

        assert isinstance(verdict, Match)
        assert verdict.product_family_id == THERMOS

    @pytest.mark.parametrize("description", ["TERMOMETRO DIGITAL", "TAPA PLASTICA"])
    def test_rejects_words_that_only_look_alike(self, description: str) -> None:
        assert self.classify(description) is None

    def test_every_keyword_must_be_close(self) -> None:
        # "botellas" se parece, pero falta algo parecido a "termica".
        assert self.classify("BOTELLAS DE VIDRIO") is None

    def test_threshold_is_configurable(self) -> None:
        strict = SimilarityStrategy(RULES, min_similarity=0.95)

        assert strict.classify(words_of("TERMOS")) is None

    def test_empty_description_gives_no_answer(self) -> None:
        assert self.strategy.classify(()) is None


class TestMemoryStrategy:
    strategy = MemoryStrategy((Decision("Caja organizadora, 30 L", FRUIT_CONTAINER),))

    def classify(self, description: str) -> Verdict:
        return self.strategy.classify(words_of(description))

    def test_remembers_the_family_chosen_for_the_same_description(self) -> None:
        assert self.classify("CAJA ORGANIZADORA 30 L") == Match(
            FRUIT_CONTAINER, 1.0, Method.MANUAL
        )

    def test_a_different_description_is_not_remembered(self) -> None:
        assert self.classify("CAJA ORGANIZADORA 50 L") is None

    def test_a_description_left_unclassified_is_remembered_as_dismissed(self) -> None:
        strategy = MemoryStrategy((Decision("REPUESTO SUELTO", None),))

        assert strategy.classify(words_of("repuesto suelto")) == Dismissed()


class TestClassifier:
    classifier = Classifier.for_catalog(Catalog(rules=RULES, materials=(), brands=()))

    def test_a_decision_beats_the_rules(self) -> None:
        catalog = Catalog(
            rules=RULES,
            materials=(),
            brands=(),
            decisions=(Decision("TERMO ACERO 24OZ", MUG),),
        )

        result = Classifier.for_catalog(catalog).classify("termo acero 24oz")

        assert result == Classification(
            product_family_id=MUG,
            confidence=1.0,
            method=Method.MANUAL,
            review_reason=None,
        )

    def test_a_dismissed_description_is_not_classified_nor_sent_to_review(
        self,
    ) -> None:
        catalog = Catalog(
            rules=RULES,
            materials=(),
            brands=(),
            decisions=(Decision("TERMO ACERO 24OZ", None),),
        )

        result = Classifier.for_catalog(catalog).classify("termo acero 24oz")

        assert result == Classification(
            product_family_id=None,
            confidence=None,
            method=Method.MANUAL,
            review_reason=None,
        )

    def test_exact_rule_comes_first(self) -> None:
        assert self.classifier.classify("TERMO ACERO 24OZ") == Classification(
            product_family_id=THERMOS,
            confidence=1.0,
            method=Method.RULE,
            review_reason=None,
        )

    def test_falls_back_to_similarity(self) -> None:
        result = self.classifier.classify("TERMOS ACERO 24OZ")

        assert result.product_family_id == THERMOS
        assert result.method is Method.SIMILARITY
        assert result.review_reason is None

    def test_ambiguous_rows_go_to_review_with_their_candidates(self) -> None:
        assert self.classifier.classify("SET TERMO Y TAZA") == Classification(
            product_family_id=None,
            confidence=None,
            method=Method.RULE,
            review_reason=ReviewReason.AMBIGUOUS,
            candidate_family_ids=frozenset({THERMOS, MUG}),
        )

    def test_context_words_beat_a_single_word(self) -> None:
        classifier = Classifier.for_catalog(
            Catalog(
                rules=(Rule("vaso", GLASS), Rule("vaso fruta", FRUIT_CONTAINER)),
                materials=(),
                brands=(),
            )
        )

        result = classifier.classify(
            "VASO DE PLASTICO CON TAPA, PARA EMBALAJE DE FRUTA FRESCA"
        )

        assert result.product_family_id == FRUIT_CONTAINER
        assert result.method is Method.RULE

    def test_unclassified_rows_are_kept_for_review(self) -> None:
        assert self.classifier.classify("HIELERA PORTATIL 20L") == Classification(
            product_family_id=None,
            confidence=None,
            method=None,
            review_reason=ReviewReason.UNCLASSIFIED,
        )

    def test_empty_catalog_sends_everything_to_review(self) -> None:
        classifier = Classifier.for_catalog(Catalog(rules=(), materials=(), brands=()))

        result = classifier.classify("TERMO ACERO")

        assert result.review_reason is ReviewReason.UNCLASSIFIED

    @pytest.mark.parametrize(
        "description",
        ["TERMO", "TERMOS", "SET TERMO Y TAZA", "HIELERA", "", "\x00\x00"],
    )
    def test_no_row_is_discarded(self, description: str) -> None:
        result = self.classifier.classify(description)

        assert (result.product_family_id is None) != (result.review_reason is None)


class FixedStrategy:
    """Estrategia de prueba: responde siempre lo mismo y anota si la llamaron."""

    def __init__(self, verdict: Verdict) -> None:
        self.verdict = verdict
        self.calls = 0

    def classify(self, description_words: Sequence[str]) -> Verdict:
        self.calls += 1
        return self.verdict


class TestStrategyOrder:
    def test_first_strategy_that_answers_decides(self) -> None:
        silent = FixedStrategy(None)
        first = FixedStrategy(Match(GLASS, 0.9, Method.SIMILARITY))
        never_asked = FixedStrategy(Match(MUG, 1.0, Method.RULE))

        result = Classifier([silent, first, never_asked]).classify("VASO")

        assert result.product_family_id == GLASS
        assert (silent.calls, first.calls, never_asked.calls) == (1, 1, 0)

    def test_an_ambiguous_answer_stops_the_chain(self) -> None:
        ambiguous = FixedStrategy(Ambiguous(frozenset({THERMOS, MUG}), Method.RULE))
        never_asked = FixedStrategy(Match(MUG, 1.0, Method.SIMILARITY))

        result = Classifier([ambiguous, never_asked]).classify("SET")

        assert result.review_reason is ReviewReason.AMBIGUOUS
        assert never_asked.calls == 0

    def test_a_new_strategy_plugs_in_without_touching_the_others(self) -> None:
        extra: ClassificationStrategy = FixedStrategy(
            Match(GLASS, 0.7, Method.SIMILARITY)
        )
        classifier = Classifier([RuleStrategy(RULES), extra])

        assert classifier.classify("TERMO").product_family_id == THERMOS
        assert classifier.classify("VASO").product_family_id == GLASS

    def test_strategies_satisfy_the_protocol(self) -> None:
        strategies: list[ClassificationStrategy] = [
            RuleStrategy(RULES),
            SimilarityStrategy(RULES),
        ]

        assert len(strategies) == 2
