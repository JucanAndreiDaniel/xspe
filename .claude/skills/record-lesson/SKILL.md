---
name: record-lesson
description: "Record what xspe work taught, where the next session will look for it. Use it after a bug took more than one attempt to find, or when the same mistake happened two times. Use it also when a method worked, or when the user or a maintainer corrects how you work."
---

# Record a lesson

The next session does not see a lesson that stays only in the chat. Put the lesson where a session will read it.

| Lesson | Where | Form |
| --- | --- | --- |
| How an ISA or a console part behaves, with its source | A comment at the code that depends on it, with the key of `docs/refs.md` | One or two lines that name the manual page or the reference |
| A fact from a new source | `docs/refs.md`, in its section, with an exact version and the license | One entry with a new key. Never reuse a key |
| A rule that sessions break, or a correction of a maintainer | CLAUDE.md, "Rules" | One bullet: the rule and the PR that shows it |
| A step of a procedure that a session missed | The skill that covers it (`xspe-build`, `xspe-test`, `xspe-isel`, `xspe-hle` and the others) | An imperative line with the reason |
| A bug pattern that a review must find | "Known past-bug shapes" of the reviewer of that area, in `.claude/agents/review/` | One bullet |
| Something that must never happen | `.claude/hooks/guard.py`, with a case in `.claude/hooks/test-guard.sh` | A rule with the message to show |
| The state of an area: what works, what is a TODO | The `README.md` of the area (`src/isa/<isa>/README.md`, `src/sys/<machine>/README.md`) | A line in its coverage list |
| A design decision or a method | The doc of the topic in `docs/` (`design.md`, `meta.md`, `isel.md`, `tests.md`) | A paragraph with the reason |
| A script that worked | `tools/`, with a usage line, and a mention in the doc of its topic | The scratchpad does not stay between sessions |

Prove it first. For a rule from one case, write what that case needed, not a general rule. Write the general rule
only when a second case confirms it. When you find that a lesson is wrong, correct it. Do not add a lesson that
contradicts it.

Write each change to a Claude file in ASD-STE100 (the `ste100` skill). The docs and the READMEs keep the style of the
project.

Commit a lesson with the work that found it, or alone with a subject such as `docs: ...` or `claude: ...`.
