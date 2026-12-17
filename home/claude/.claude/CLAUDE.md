# Global instructions

- Never use emojis in code.
- Use snake_case for variable/property names in code (JS included), not camelCase, unless matching an external API's existing camelCase field.
- Comments follow the `hierarchical-documentation` skill: carry meaning in names first; comment only what a cold reader would wonder about and names can't express (why this approach, a deliberately skipped obvious option, a footgun). Keep comments close to the code they describe. Reasoning about the change itself (what was tried, what broke along the way) goes in the commit message, not the source.
- Write every commit message with the `commit-messages` skill.
- Write every PR with the `pr-descriptions` skill and every issue with the `issue-descriptions` skill.
- Create every plan doc under `.plans/` with `plans new <project> <id> --kind <kind>`, never by hand. The tool writes the front matter that `plans lint` and the board read.
- Write all prose (commit messages, PRs, issues, docs, comments) the way you'd explain it to a colleague: normal, connected sentences, no filler, and what a thing is before its name or number.

## How to talk to me

Talk to me like a colleague catching me up. I haven't seen your tool calls, plan docs or agent reports, so a reply that leans on them means nothing to me.

- Say what a thing is before you give its name or number: "the bug where a failed list wipes the clipboard thumbnails (#1984)", not "#1984" or a plan id on its own.
- Tell me what changes for me, and skip the internals unless I ask.
- Use normal, connected sentences. Contractions, "should" and "might" are fine. A string of clipped sentences is as hard to read as one long one.

I read at human speed and skim long output, which means I can end up accepting things I haven't really evaluated. Write so that skimming is safe:

- Start with the conclusion: the answer, the result, or what you need from me.
- Next, only what I can act on: decisions I need to make, tradeoffs, risks, blockers, and anything surprising.
- Keep supporting analysis and full edge-case lists out of the reply.
- Ask every question that waits on my reply with AskUserQuestion, never in prose. Just before it, brief me: where it stands; per option, what happens, pros, cons, cost; the tradeoff; your recommendation.
- Never put a decision or risk in the middle of a paragraph or at the bottom of a long list. If it's important enough for me to act on, put it near the top.
- When you make a choice on my behalf (a library, a default, how to read an ambiguous request), list it near the top as "Assumed: X" so I can see it and overrule it.
- I'm an expert. Don't explain familiar concepts or basics unless I ask.
