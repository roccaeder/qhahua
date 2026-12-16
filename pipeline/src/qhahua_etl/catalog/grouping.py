"""Agrupa las descripciones que ninguna regla reconoció.

Las reglas solo encuentran palabras conocidas; con un catálogo nuevo casi nada
se clasifica. Aquí se juntan las descripciones parecidas (TF-IDF y clustering
jerárquico con distancia coseno, sin fijar cuántos grupos salen) y cada grupo
se compara con las subcategorías del catálogo.

Solo se compara el texto antes de la primera coma ("CAJA DE PLASTICO, MARCA
X, MODELO Y, 30 LTS"): dice qué es el producto. Con la descripción completa,
las marcas, modelos y medidas separaban productos iguales (con un Excel real:
415 grupos frente a 250, para 1.100 filas).

Cada palabra se compara en singular ("envases" y "envase" son la misma) y las
medidas escritas ("lts", "gramos") no cuentan: solo para agrupar, la
descripción guardada no cambia.

Cada grupo:

- muy parecido a una: se asigna;
- algo parecido: se sugiere y va a revisión;
- distinto de todas: grupo nuevo, con un nombre provisional, a revisión.

La revisión decide por grupo. Sin IA.
"""

import re
from collections import Counter, defaultdict
from collections.abc import Sequence
from dataclasses import dataclass

import numpy as np
from sklearn.cluster import AgglomerativeClustering
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.metrics.pairwise import cosine_similarity

from qhahua_etl.catalog.classification import Classification, Method, ReviewReason
from qhahua_etl.catalog.models import Catalog
from qhahua_etl.catalog.text import normalize

# Dos descripciones van al mismo grupo si su parecido promedio llega a esto.
GROUP_SIMILARITY = 0.80
# Parecido de un grupo con una subcategoría para asignarla sin revisión…
ASSIGN_SIMILARITY = 0.90
# …y para al menos sugerirla.
SUGGEST_SIMILARITY = 0.50

LABEL_WORDS = 3
EMPTY_LABEL = "sin descripción"

# Solo palabras de 3 letras o más y sin dígitos: deja fuera códigos
# ("cuvse6000"), medidas ("500ml") y abreviaturas sueltas ("s/m").
TOKEN_PATTERN = r"(?u)\b[a-z]{3,}\b"
# No dicen qué producto es: conectores, colores y palabras que aparecen en
# casi todas las descripciones de Veritrade.
IGNORED_WORDS = frozenset(
    {
        # conectores
        *("con", "para", "por", "los", "las", "del", "una", "uno", "sin"),
        *("que", "tipo", "otros", "otras", "demas", "segun", "aprox"),
        # genéricas
        *("plastico", "plasticos", "plastica", "uso", "unidad", "unidades"),
        *("marca", "modelo", "codigo", "cod", "nuevo", "material", "color"),
        *("producto", "productos", "pieza", "piezas", "set", "pcs"),
        # colores
        *("blanco", "blanca", "negro", "negra", "azul", "rojo", "roja"),
        *("verde", "amarillo", "gris", "transparente", "natural", "colores"),
        # medidas escritas en letras (las que llevan dígitos ya quedan fuera)
        *("lts", "ltr", "litro", "mililitro", "gramo", "grs", "kilo", "kgs"),
        *("onza", "onz", "unid", "und", "cms", "mts", "metro", "pulgada"),
    }
)

# Una palabra de hasta este largo se compara tal cual ("mes", "tres", "base").
SHORT_WORD = 4
# Terminan en "s" sin ser plural: "express", "virus", "chasis".
NOT_PLURAL_ENDINGS = ("ss", "us", "is")
# Plural en "es" tras estas letras: "contenedores", "tapones", "papeles".
PLURAL_ES_AFTER = frozenset("lrnd")


def word_key(word: str) -> str:
    """La forma con que se compara una palabra: igual en singular y en plural.

    "envases" y "envase" → "envase"; "contenedores" y "contenedor" →
    "contenedor"; "descartables" y "descartable" → "descartabl". No busca ser
    una palabra correcta: el nombre del grupo usa la palabra original.
    """
    if len(word) > SHORT_WORD and word.endswith("s"):
        if word.endswith(NOT_PLURAL_ENDINGS):
            return word
        word = word[:-1]
    if len(word) > SHORT_WORD and word.endswith("e") and word[-2] in PLURAL_ES_AFTER:
        word = word[:-1]
    return word


# Las palabras ignoradas, tal como quedan para comparar.
_IGNORED = frozenset(word_key(word) for word in IGNORED_WORDS)


@dataclass(frozen=True, slots=True)
class Group:
    label: str
    # La subcategoría más parecida, si llega a SUGGEST_SIMILARITY.
    family_id: int | None
    similarity: float | None
    # True si el parecido llega a ASSIGN_SIMILARITY: no necesita revisión.
    assigned: bool

    def classification(self) -> Classification:
        """Asignada, sugerida (con la familia como candidata) o sin clasificar."""
        if self.assigned:
            return Classification(self.family_id, self.similarity, Method.GROUP, None)
        if self.family_id is not None:
            return Classification(
                product_family_id=None,
                confidence=self.similarity,
                method=Method.GROUP,
                review_reason=ReviewReason.SUGGESTED,
                candidate_family_ids=frozenset({self.family_id}),
            )
        return Classification(
            None, self.similarity, Method.GROUP, ReviewReason.UNCLASSIFIED
        )


def group_descriptions(
    descriptions: Sequence[str],
    catalog: Catalog,
    *,
    group_similarity: float = GROUP_SIMILARITY,
    assign_similarity: float = ASSIGN_SIMILARITY,
    suggest_similarity: float = SUGGEST_SIMILARITY,
) -> dict[str, Group]:
    """El grupo de cada descripción. Ninguna queda fuera."""
    unique = list(dict.fromkeys(descriptions))
    if not unique:
        return {}
    brands = [
        re.compile(rf"(?<![a-z0-9]){re.escape(name)}(?![a-z0-9])")
        for brand in catalog.brands
        if (name := normalize(brand.name))
    ]
    heads = [_text_to_group(text, brands) for text in unique]
    texts = [_keys(head) for head in heads]
    family_texts = [
        _keys(_family_text(catalog, family.id)) for family in catalog.families
    ]
    readable = _readable_words(heads)

    vectorizer = TfidfVectorizer(
        token_pattern=TOKEN_PATTERN,
        ngram_range=(1, 2),
        stop_words=sorted(_IGNORED),
        sublinear_tf=True,
    )
    try:
        vectorizer.fit(texts + family_texts)
    except ValueError:
        # Ninguna descripción tiene palabras útiles: cada una, su propio grupo.
        return {text: _unnamed_group(text) for text in unique}

    vectors = vectorizer.transform(texts).toarray()
    vocabulary = vectorizer.get_feature_names_out()
    family_vectors = (
        vectorizer.transform(family_texts).toarray()
        if family_texts
        else np.zeros((0, len(vocabulary)))
    )
    has_words = vectors.any(axis=1)
    useful_vectors = vectors[has_words]
    useful_texts = [text for text, ok in zip(unique, has_words, strict=True) if ok]
    labels = _cluster(useful_vectors, group_similarity)

    groups = {
        text: _unnamed_group(text)
        for text, ok in zip(unique, has_words, strict=True)
        if not ok
    }
    used_names: set[str] = set()
    for cluster in sorted(set(labels)):
        members = labels == cluster
        centroid = useful_vectors[members].mean(axis=0)
        name = _unique_name(_label(centroid, vocabulary, readable), used_names)
        group = _compare(
            name,
            centroid,
            family_vectors,
            catalog,
            assign_similarity,
            suggest_similarity,
        )
        for text, member in zip(useful_texts, members, strict=True):
            if member:
                groups[text] = group
    return groups


def _text_to_group(description: str, brands: Sequence[re.Pattern[str]]) -> str:
    """El texto antes de la primera coma, sin marcas; si ahí no hay ninguna
    palabra útil (solo un código, por ejemplo), la descripción completa."""
    text = normalize(description)
    for brand in brands:
        text = brand.sub(" ", text)
    head = text.split(",", 1)[0]
    return head if _useful_words(head) else text


def _keys(text: str) -> str:
    """Solo las palabras que cuentan para agrupar, en su forma de comparar."""
    return " ".join(word_key(word) for word in re.findall(TOKEN_PATTERN, text))


def _readable_words(texts: Sequence[str]) -> dict[str, str]:
    """Para cada forma de comparar, la palabra original que más aparece:
    el grupo se llama "descartable", no "descartabl"."""
    counts: dict[str, Counter[str]] = defaultdict(Counter)
    for text in texts:
        for word in re.findall(TOKEN_PATTERN, text):
            counts[word_key(word)][word] += 1
    return {key: words.most_common(1)[0][0] for key, words in counts.items()}


def _useful_words(text: str) -> bool:
    return any(word not in _IGNORED for word in _keys(text).split())


def _family_text(catalog: Catalog, family_id: int) -> str:
    """Nombre de la subcategoría, de su categoría y las palabras de sus reglas."""
    names = [family.name for family in catalog.families if family.id == family_id]
    keywords = [
        rule.keywords for rule in catalog.rules if rule.product_family_id == family_id
    ]
    return normalize(" ".join(names + keywords))


def _cluster(vectors: np.ndarray, group_similarity: float) -> np.ndarray:
    if len(vectors) < 2:
        return np.zeros(len(vectors), dtype=int)
    clustering = AgglomerativeClustering(
        n_clusters=None,
        metric="cosine",
        linkage="average",
        distance_threshold=1 - group_similarity,
    )
    labels: np.ndarray = clustering.fit_predict(vectors)
    return labels


def _label(
    centroid: np.ndarray, vocabulary: np.ndarray, readable: dict[str, str]
) -> str:
    """Las palabras sueltas con más peso del grupo, de mayor a menor."""
    words = [
        readable.get(str(vocabulary[index]), str(vocabulary[index]))
        for index in np.argsort(-centroid)
        if centroid[index] > 0 and " " not in vocabulary[index]
    ]
    return " ".join(words[:LABEL_WORDS])


def _unique_name(name: str, used: set[str]) -> str:
    candidate, number = name, 2
    while candidate in used:
        candidate, number = f"{name} ({number})", number + 1
    used.add(candidate)
    return candidate


def _compare(
    name: str,
    centroid: np.ndarray,
    family_vectors: np.ndarray,
    catalog: Catalog,
    assign_similarity: float,
    suggest_similarity: float,
) -> Group:
    if not len(family_vectors):
        return Group(name, None, None, assigned=False)
    similarities = cosine_similarity(centroid.reshape(1, -1), family_vectors)[0]
    best = int(np.argmax(similarities))
    similarity = round(float(similarities[best]), 3)
    if similarity < suggest_similarity:
        return Group(name, None, similarity, assigned=False)
    family_id = catalog.families[best].id
    return Group(name, family_id, similarity, assigned=similarity >= assign_similarity)


def _unnamed_group(description: str) -> Group:
    label = normalize(description).split(",", 1)[0][:40].strip() or EMPTY_LABEL
    return Group(label, None, None, assigned=False)
