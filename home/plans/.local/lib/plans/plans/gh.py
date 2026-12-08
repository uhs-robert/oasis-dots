"""The `lint --gh` checks: a doc that outlived its PR, branch or issue on GitHub, asked through the `gh` CLI."""

import json
import re
import subprocess

from .validate import NO_REFERENCE, Finding, key_line

UNSET = NO_REFERENCE
GONE = re.compile(r"HTTP 404|Not Found")
TIMEOUT_SECONDS = 30
TIMED_OUT = "gh timed out"
# `#12` or `PR 12`, not the `#12` of `org/repo#12` (another repo) or of a word such as `abc#12`.
WAITING_PR = re.compile(r"(?<![\w/])(?:#|PR\s*#?)(\d+)\b", re.IGNORECASE)


class GhMissing(Exception):
    pass


def gh(repo, *args):
    try:
        return subprocess.run(["gh", *args], cwd=repo, capture_output=True, text=True, timeout=TIMEOUT_SECONDS)
    except FileNotFoundError as error:
        raise GhMissing("this needs the gh CLI") from error
    except subprocess.TimeoutExpired:
        # A failed call, so each check reports it as a gh-error finding.
        return subprocess.CompletedProcess(["gh", *args], 1, "", f"{TIMED_OUT} after {TIMEOUT_SECONDS} s")


def number_or_url(value):
    """`12`, `#12` or a URL, as gh takes it."""
    text = str(value)
    return text[1:] if text.startswith("#") else text


def check(repo, docs):
    findings = []
    for doc in docs:
        findings += check_pr(repo, doc) + check_issue(repo, doc) + check_branch(repo, doc)
    # An earlier timeout already showed gh is unreachable, so the waiting check does not pay another one.
    if any(finding.rule == "gh-error" and TIMED_OUT in finding.message for finding in findings):
        return findings
    return findings + check_waiting(repo, docs)


def check_waiting(repo, docs):
    """A warning for each doc whose `waiting_on` names a PR that has merged. It stays quiet where it cannot ask: gh
    missing, a failed call (the PR may not exist) or a timeout, which also ends all further asking in this run, so an
    offline run pays the timeout once. A state is cached per PR number for the run."""
    findings, states = [], {}
    for doc in docs:
        waiting_on = doc.keys.get("waiting_on")
        if not isinstance(waiting_on, str):
            continue
        for number in dict.fromkeys(WAITING_PR.findall(waiting_on)):
            if number not in states:
                try:
                    state, error = view_state(repo, "pr", number)
                except GhMissing:
                    return findings
                if error and error.startswith(TIMED_OUT):
                    return findings
                states[number] = state
            if states[number] == "MERGED":
                findings.append(Finding(doc.path, key_line(doc, "waiting_on"), "warn-waiting-pr",
                                        f"waiting_on names PR {number}, which has merged; clear it, or name the blocker in depends_on"))
    return findings


def check_pr(repo, doc):
    pr = doc.keys.get("pr")
    if pr in UNSET:
        return []
    state, error = view_state(repo, "pr", pr)
    if error:
        return [Finding(doc.path, key_line(doc, "pr"), "gh-error", f"could not read pr {pr}: {error}")]
    if state in ("MERGED", "CLOSED"):
        return [Finding(doc.path, key_line(doc, "pr"), "gh-pr", f"pr {pr} is {state.lower()}; finish or delete the doc")]
    return []


def check_issue(repo, doc):
    issue = doc.keys.get("issue")
    if issue in UNSET:
        return []
    state, error = view_state(repo, "issue", issue)
    if error:
        return [Finding(doc.path, key_line(doc, "issue"), "gh-error", f"could not read issue {issue}: {error}")]
    if state == "CLOSED":
        return [Finding(doc.path, key_line(doc, "issue"), "gh-issue", f"issue {issue} is closed")]
    return []


def check_branch(repo, doc):
    branch = doc.keys.get("branch")
    if branch in UNSET:
        return []
    # git/ref (singular) matches only the exact ref. git/refs also matches a branch whose name starts with this one.
    result = gh(repo, "api", f"repos/{{owner}}/{{repo}}/git/ref/heads/{branch}", "--silent")
    if result.returncode == 0:
        return []
    if GONE.search(result.stderr):
        return [Finding(doc.path, key_line(doc, "branch"), "gh-branch", f"branch {branch} is not on the remote")]
    return [Finding(doc.path, key_line(doc, "branch"), "gh-error", f"could not read branch {branch}: {first_line(result.stderr)}")]


def view_state(repo, noun, value):
    result = gh(repo, noun, "view", number_or_url(value), "--json", "state")
    if result.returncode != 0:
        return None, first_line(result.stderr)
    try:
        return json.loads(result.stdout)["state"], None
    except (ValueError, KeyError):
        return None, f"unexpected gh output {result.stdout[:80]!r}"


def first_line(text):
    return (text.strip().splitlines() or ["gh failed"])[0]
