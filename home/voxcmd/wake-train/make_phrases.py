"""Writes the voxcmd command phrases the run-in positives and the speech negatives are built from.

Reads the integrations' `examples` lists, keeps the ones without a <placeholder> (those are real, sayable phrases) and
adds the bare exit words. Run with the system python (3.11+ for tomllib):
    python3 -I make_phrases.py <integrations_dir> <out_file>
"""
import sys
import tomllib
from pathlib import Path

EXIT_WORDS = ["exit", "quit", "cancel", "stop"]


def main(integrations_dir: str, out_file: str) -> None:
    phrases: set[str] = set(EXIT_WORDS)
    for toml_path in sorted(Path(integrations_dir).glob("*.toml")):
        data = tomllib.loads(toml_path.read_text())
        for phrase in data.get("examples", []):
            if "<" in phrase or ">" in phrase:
                continue
            cleaned = phrase.lower().replace(",", "").strip()
            phrases.add(cleaned.removeprefix("cortana "))
    Path(out_file).write_text("\n".join(sorted(phrases)) + "\n")
    print(f"{len(phrases)} phrases -> {out_file}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
