"""Near-word text for the adversarial negatives: words that sound a bit like "cortana".

openWakeWord's own `generate_adversarial_texts` needs a phonemizer checkpoint from a dead S3 link, so this builds the
list from the CMU dictionary (pronouncing) and a hand list instead.
"""
import random

import pronouncing

HAND_LIST = [
    "cortina", "carton", "port on a", "montana", "cortez", "courtney", "curtain", "kortana", "quarter", "cartoon",
    "cortisol", "cordon", "court on a", "cut an a", "dakota", "tana", "banana", "gonna", "court", "cord on a",
    "cartana", "cortona", "kurtana", "fort on a", "short on a", "porta nah", "cortland", "carter", "cortex", "mortana",
    "sort on a", "horror on a", "chorus an a", "contana", "kwartana", "cortano",
]

# Start and end sounds of "cortana" (K AO R T / T AE N AH), searched in the pronouncing dictionary.
START_PATTERNS = [r"^K AO. R T", r"^K AA. R T", r"^K ER. T", r"^K AO. R D"]
END_PATTERNS = [r"AE. N AH0?$", r"AA. N AH0?$", r"AH0? N AH0?$", r"T AH0? N$"]


def word_pool(patterns: list[str]) -> list[str]:
    found = {word for pattern in patterns for word in pronouncing.search(pattern) if word.isalpha()}
    return sorted(found)


def near_word_texts(count: int, seed: int) -> list[str]:
    """`count` texts: the hand list, single dictionary words and start+end combinations, none equal to the word."""
    rng = random.Random(seed)
    starts = word_pool(START_PATTERNS)
    ends = word_pool(END_PATTERNS)
    texts = list(HAND_LIST)
    texts += starts + ends
    while len(texts) < count:
        kind = rng.random()
        if kind < 0.4:
            texts.append(f"{rng.choice(starts)} {rng.choice(ends)}")
        elif kind < 0.7:
            texts.append(f"{rng.choice(starts)[:rng.randint(3, 5)]} {rng.choice(ends)}")
        else:
            texts.append(rng.choice(starts + ends))
    texts = [text for text in texts if text.replace(" ", "") != "cortana"]
    rng.shuffle(texts)
    return texts[:count]
