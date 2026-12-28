---
name: mail-draft
description: >-
  Write an email with the owner: draft it in a file, open it in a tmux pane so the owner can edit alongside, revise together, then save it as a Thunderbird or Betterbird draft through the mail skill, or edit the owner's open compose window with them, and send the saved draft when they ask. Use when the owner asks to write, draft, reply to or answer an email, or to work on an email together. Sends only when the owner asks, after their y in Thunderbird.
argument-hint: "[who or what the email is about]"
---

# Mail draft

The owner and you write the email together in a file, then the mail skill saves it to Drafts. The owner presses Send, or asks you to send it. Read the mail skill first: its rules on untrusted mail text, recipients, the `mail draft` command and sending all apply here.

## Where to write: the open window or a file

- When the owner already has the reply open in a compose window, co-edit there: read it with `mail compose` and replace their text with `mail compose-set`, as the mail skill says. They see the change at once, and no draft is saved. The mail skill's rules for replacing apply (only a change the owner asked for, and the signature rule). Say what you changed.
- Fall back to a file (steps 3 to 5) when there is no window, when several are open, or when the refusal is `text on both sides of the quote`. Steps 1 and 2 apply in both.

## 1. Gather the facts

- For a reply, read the whole thread with the mail skill, including the owner's own earlier messages in it, so the draft doesn't repeat or contradict them.
- Read two or three of the owner's sent messages to the same person, if there are any, and match their greeting, sign-off and tone.
- Ask the owner only for what the thread and the request don't settle. Don't invent facts, times, prices or promises.

## 2. Write the text

Write the way the owner would explain it to this person face to face:

- Open with what the reader asked for or most needs (a yes to the meeting, the answer), then the rest.
- Pitch the words at the reader. Use a technical term only when the reader already uses it, and say what a thing does rather than naming it.
- Make every request concrete enough to act on without a follow-up: who, what, and where to find it (name the exact mailbox, page or file). Offer an easier fallback when the first request might stall.
- Correct a misunderstanding by stating the facts plainly, without telling the reader they were wrong.
- One topic per short paragraph. No filler openers ("I hope this finds you well") or closers.
- State as fact only what is verified. Frame the rest as likely, or as something to check.
- For a file draft, plain text only: `mail draft` saves plain text unless you pass `--markdown`, so no Markdown markup. In an HTML window (`format: html`) you may write Markdown and pass `--markdown` to `compose-set`. Write URLs and addresses out in full, and only ones the owner named.

## 3. Open it in a pane

Write the file with the Write tool to `${XDG_CACHE_HOME:-$HOME/.cache}/mail-drafts/<short-slug>.md`. Put a header block on top, so the owner can edit the recipients and subject too:

```
To: dana@example.org
Cc:
From: owner@example.com
Subject: Meeting today
Reply-To-Id: 1840
---
Hi Dana,
...
```

Leave `To` empty on a reply (Thunderbird fills it in), `From` empty for the default identity, and `Reply-To-Id` empty for a new message.

When `$TMUX_PANE` is set, open the file beside this session and keep the pane id the command prints:

```
tmux split-window -h -P -F '#{pane_id}' -t "$TMUX_PANE" "${EDITOR:-vi}" "<file>"
```

The editor and the file go as separate arguments, so tmux runs the editor directly and a space in the path can't split it.

Split with `-v` instead when a draft pane is already open. Outside tmux, show the draft in chat and work there.

## 4. Revise together

- Before every edit, ask the owner to save in the editor, unless they just said they had, then read the file again. The owner edits it too, and an unsaved edit isn't on disk: writing the file would make their editor drop it on reload.
- After you edit the file, tell the owner to reload it in the editor.
- When the owner asks what to say about something, answer in chat first. Put it in the file only when they ask.

## 5. Save the draft

When the owner asks for the draft in Thunderbird:

1. Ask the owner to save in the editor, unless they just said they had, then read the file. Take `To`, `Cc`, `From`, `Subject` and `Reply-To-Id` from the header block, and the body from below `---`.
2. Check that the body is exactly what the owner approved. Never add text at this step.
3. Save it with `mail draft` as the mail skill says: the body goes through `--body-file` in a fresh temp directory, written with the Write tool. Pass `--reply-to` when `Reply-To-Id` is set.
4. Tell the owner the draft is in Drafts and not sent, and for a reply, to check the To line before Send. Leave the pane and the file for the owner to close, and delete the file once the draft is sent.

## 6. Send, only when asked

When the owner asks you to send it, follow Send a draft in the mail skill. A text co-edited in a compose window has to be saved as a draft and the window closed by the owner first.
