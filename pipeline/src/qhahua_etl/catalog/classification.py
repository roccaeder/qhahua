"""Qué familia del catálogo es cada fila, según su descripción.

Patrón Strategy: el `Classifier` prueba sus estrategias en orden (memoria,
reglas, similitud) y se queda con la primera que responde. Cada estrategia
decide sola si está segura; si no, no responde y pasa a la siguiente.
Ninguna fila se descarta: lo que nadie clasifica sale con su motivo de revisión.
"""

from collections.abc import Iterable, Sequence
from dataclasses import dataclass
from difflib import SequenceMatcher
from enum import StrEnum
from functools import lru_cache
from typing import Protocol

from qhahua_etl.catalog.models import Catalog, Decision, Rule
from qhahua_etl.catalog.text import normalize, words

FULL_CONFIDENCE = 1.0
# "termos" ≈ "termo" (0.91) y "botellas" ≈ "botella" (0.93) pasan;
# "termometro" (0.67) y "tapa" frente a "taza" (0.75) no.
MIN_WORD_SIMILARITY = 0.8
# Las descripciones repiten mucho vocabulario: se recuerda cada par ya comparado.
_SIMILARITY_CACHE_SIZE = 100_000


class Method(StrEnum):
    # Lo decidió una persona en la revisión (memoria): nunca lo pisan las reglas.
    MANUAL = "manual"
    RULE = "rule"
    SIMILARITY = "similarity"
    # Agrupada con descripciones parecidas (grouping.py).
    GROUP = "group"


class ReviewReason(StrEnum):
    AMBIGUOUS = "ambiguous"
    UNCLASSIFIED = "unclassified"
    # Su grupo se parece a una familia, pero no lo bastante para asignarla.
    SUGGESTED = "suggested"


@dataclass(frozen=True, slots=True)
class Match:
    product_family_id: int
    confidence: float
    method: Method


@dataclass(frozen=True, slots=True)
class Ambiguous:
    """Varias familias distintas empatan; un analista elige."""

    candidate_family_ids: frozenset[int]
    method: Method


@dataclass(frozen=True, slots=True)
class Dismissed:
    """Una persona decidió no clasificarla: sin subcategoría y sin grupo."""


type Verdict = Match | Ambiguous | Dismissed | None


class ClassificationStrategy(Protocol):
    def classify(self, description_words: Sequence[str]) -> Verdict:
        """Devuelve None cuando no está segura, para que pruebe la siguiente."""
        ...


@dataclass(frozen=True, slots=True)
class Classification:
    """Resultado de una fila: o tiene familia, o tiene motivo de revisión."""

    product_family_id: int | None
    confidence: float | None
    method: Method | None
    review_reason: ReviewReason | None
    candidate_family_ids: frozenset[int] = frozenset()


@dataclass(frozen=True, slots=True)
class _Keywords:
    words: frozenset[str]
    product_family_id: int


def _keywords(rules: Iterable[Rule]) -> tuple[_Keywords, ...]:
    return tuple(
        _Keywords(frozenset(rule_words), rule.product_family_id)
        for rule in rules
        if (rule_words := words(normalize(rule.keywords)))
    )


def _pick(scored: Iterable[tuple[tuple[float, int], int]], method: Method) -> Verdict:
    """Elige la familia con mejor puntaje; si empatan familias distintas, es ambigua.

    El puntaje es (confianza, cantidad de palabras de la regla).
    """
    candidates = list(scored)
    if not candidates:
        return None
    best = max(score for score, _ in candidates)
    families = frozenset(family for score, family in candidates if score == best)
    if len(families) > 1:
        return Ambiguous(families, method)
    (family,) = families
    return Match(family, best[0], method)


def memory_key(description: str) -> tuple[str, ...]:
    """Cómo se reconoce una descripción ya decidida: sus palabras limpias
    (sin mayúsculas, tildes ni puntuación)."""
    return words(normalize(description))


def out_of_market_keys(decisions: Iterable[Decision]) -> frozenset[tuple[str, ...]]:
    """Las descripciones que la revisión marcó fuera de mercado."""
    return frozenset(
        memory_key(decision.description)
        for decision in decisions
        if decision.out_of_market
    )


class MemoryStrategy:
    """La subcategoría que una persona ya eligió para esta misma descripción.

    Compara las palabras de la descripción limpia (sin mayúsculas, tildes ni
    puntuación): "Caja, 30 L" y "CAJA 30 L" son la misma.
    """

    def __init__(self, decisions: Iterable[Decision]) -> None:
        self._families = {
            memory_key(decision.description): decision.product_family_id
            for decision in decisions
        }

    def classify(self, description_words: Sequence[str]) -> Verdict:
        key = tuple(description_words)
        if key not in self._families:
            return None
        family = self._families[key]
        if family is None:
            return Dismissed()
        return Match(family, FULL_CONFIDENCE, Method.MANUAL)


class RuleStrategy:
    """La regla coincide si todas sus palabras están en la descripción, en
    cualquier orden y como palabras completas. Gana la de más palabras."""

    def __init__(self, rules: Iterable[Rule]) -> None:
        self._keywords = _keywords(rules)

    def classify(self, description_words: Sequence[str]) -> Verdict:
        present = frozenset(description_words)
        return _pick(
            (
                ((FULL_CONFIDENCE, len(keywords.words)), keywords.product_family_id)
                for keywords in self._keywords
                if keywords.words <= present
            ),
            Method.RULE,
        )


class SimilarityStrategy:
    """Como las reglas, pero acepta palabras casi iguales: plurales y errores
    de tipeo. La confianza es la de la palabra de la regla que peor coincide.

    Para ser rápida con miles de filas, solo compara palabras que empiezan con
    la misma letra y cuyo largo permite llegar al mínimo: "termos" se compara
    con "termo", "hielera" no.
    """

    def __init__(
        self, rules: Iterable[Rule], min_similarity: float = MIN_WORD_SIMILARITY
    ) -> None:
        self._keywords = _keywords(rules)
        self._min_similarity = min_similarity
        self._vocabulary_by_initial: dict[str, list[str]] = {}
        for rule_word in {
            word for keywords in self._keywords for word in keywords.words
        }:
            self._vocabulary_by_initial.setdefault(rule_word[0], []).append(rule_word)

    def classify(self, description_words: Sequence[str]) -> Verdict:
        closest = self._closest_similarities(frozenset(description_words))
        scored = (
            ((confidence, len(keywords.words)), keywords.product_family_id)
            for keywords in self._keywords
            if (confidence := min(closest.get(word, 0.0) for word in keywords.words))
            >= self._min_similarity
        )
        return _pick(scored, Method.SIMILARITY)

    def _closest_similarities(self, present: frozenset[str]) -> dict[str, float]:
        """Para cada palabra de las reglas, cuánto se le parece la más cercana
        de la descripción. Las que no llegan al mínimo no aparecen."""
        closest: dict[str, float] = {}
        for word in present:
            for rule_word in self._vocabulary_by_initial.get(word[0], ()):
                if _length_bound(rule_word, word) < self._min_similarity:
                    continue
                similarity = _word_similarity(rule_word, word)
                if similarity > closest.get(rule_word, 0.0):
                    closest[rule_word] = similarity
        return closest


def _length_bound(first: str, second: str) -> float:
    """La similitud más alta posible entre dos palabras, solo por su largo."""
    return 2 * min(len(first), len(second)) / (len(first) + len(second))


@lru_cache(maxsize=_SIMILARITY_CACHE_SIZE)
def _word_similarity(first: str, second: str) -> float:
    return SequenceMatcher(None, first, second).ratio()


class Classifier:
    """Prueba las estrategias en orden; la primera que responde decide."""

    def __init__(self, strategies: Sequence[ClassificationStrategy]) -> None:
        self._strategies = tuple(strategies)

    @classmethod
    def for_catalog(cls, catalog: Catalog) -> Classifier:
        """Primero lo decidido por personas, después las reglas exactas y la
        similitud. Lo que nadie reconoce se agrupa después (grouping.py)."""
        return cls(
            [
                MemoryStrategy(catalog.decisions),
                RuleStrategy(catalog.rules),
                SimilarityStrategy(catalog.rules),
            ]
        )

    def classify(self, description: str) -> Classification:
        description_words = words(normalize(description))
        for strategy in self._strategies:
            verdict = strategy.classify(description_words)
            if verdict is not None:
                return _to_classification(verdict)
        return Classification(
            product_family_id=None,
            confidence=None,
            method=None,
            review_reason=ReviewReason.UNCLASSIFIED,
        )


def _to_classification(verdict: Match | Ambiguous | Dismissed) -> Classification:
    match verdict:
        case Match(product_family_id, confidence, method):
            return Classification(product_family_id, confidence, method, None)
        case Dismissed():
            # Sin motivo de revisión: así no se agrupa ni vuelve a la cola.
            return Classification(None, None, Method.MANUAL, None)
        case Ambiguous(candidate_family_ids, method):
            return Classification(
                product_family_id=None,
                confidence=None,
                method=method,
                review_reason=ReviewReason.AMBIGUOUS,
                candidate_family_ids=candidate_family_ids,
            )
