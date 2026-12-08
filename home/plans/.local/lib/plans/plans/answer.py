"""`plans answer`: tick one open question and record the answer in Decisions, in one write.

An answer and its tick are one edit under the store lock, so a doc never shows an answered question that is still
open, or an answer with no Decisions bullet.
"""

import re

from . import parse, store

OPEN = "Open questions"
DECISIONS = "Decisions"
OPEN_ITEM = re.compile(r"- \[ \] (.*)")


class AnswerError(ValueError):
    """Bad n, text or doc shape. Nothing was written."""


def open_questions(content):
    """(line index in `content`, text) of each unchecked item, in file order. An indented line continues the item
    above and joins its text after a space. `plans questions` counts the same way, so n means the same in both."""
    found = []
    current = None
    for index, line in enumerate(content.splitlines()):
        item = OPEN_ITEM.fullmatch(line)
        if item:
            current = (index, [item.group(1)])
            found.append(current)
        elif current is not None and line.startswith((" ", "\t")) and line.strip():
            current[1].append(line.strip())
        else:
            current = None
    return [(index, " ".join(parts)) for index, parts in found]


def parse_number(raw):
    try:
        number = int(str(raw).strip())
    except ValueError:
        raise AnswerError(f"{raw!r} is no question number; count from 1 over the open questions") from None
    if number < 1:
        raise AnswerError(f"{raw!r} is no question number; count from 1 over the open questions")
    return number


def clean_text(text):
    text = text.strip()
    if not text or "\n" in text or "\r" in text:
        raise AnswerError("the answer must be one non-empty line")
    return text


def question_at(body, number):
    """The text of open question `number` in `body`, or raise AnswerError when the doc has no such question."""
    sections = parse.body_sections(body)
    if OPEN not in sections:
        raise AnswerError(f"the doc needs both a `## {OPEN}` and a `## {DECISIONS}` section")
    items = open_questions(sections[OPEN][1])
    if number > len(items):
        raise AnswerError(f"question {number} does not exist; the doc has {len(items)} open")
    return items[number - 1][1]


def answered_body(body, number, text, date, expected=None):
    """(new body, the question's text) with question `number` ticked and the Decisions bullet added. When `expected`
    is given and the n-th question is another one now, raise AnswerError: the list changed since the caller read it."""
    sections = parse.body_sections(body)
    if OPEN not in sections or DECISIONS not in sections:
        raise AnswerError(f"the doc needs both a `## {OPEN}` and a `## {DECISIONS}` section")
    start, content = sections[OPEN]
    items = open_questions(content)
    if number > len(items):
        raise AnswerError(f"question {number} does not exist; the doc has {len(items)} open")
    index, question = items[number - 1]
    if expected is not None and question != expected:
        raise AnswerError(f"question {number} is now {question!r}, not {expected!r}; the doc changed, read the questions again")
    lines = content.splitlines(keepends=True)
    lines[index] = lines[index].replace("- [ ]", "- [x]", 1)
    # replace_section keeps the blank lines that end the section, so they must not be in the new text as well.
    body = parse.replace_section(body, OPEN, "".join(parse.without_end_gap(lines)))
    _, decisions = parse.body_sections(body)[DECISIONS]
    kept = parse.without_end_gap(decisions.splitlines(keepends=True)) or ["\n"]
    if not kept[-1].endswith("\n"):
        kept[-1] += "\n"
    bullet = f"- {date} Q: {question} A: {text}\n"
    return parse.replace_section(body, DECISIONS, "".join(kept) + bullet), question


def apply(doc, raw_number, text, check_under_lock=None):
    """Answer question `raw_number` of `doc` and return its text. The number is checked again against the doc on disk
    under the lock, and the question must still read as it did in `doc`, so a list that changed since the caller read
    it cannot tick another item."""
    number = parse_number(raw_number)
    text = clean_text(text)
    expected = question_at(doc.body, number)
    asked = []

    def transform(body):
        new_body, question = answered_body(body, number, text, store.today(), expected)
        asked.append(question)
        return new_body

    store.update_body(doc, transform, check_under_lock=check_under_lock)
    return asked[0]
