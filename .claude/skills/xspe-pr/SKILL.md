---
name: xspe-pr
description: "The commits and the pull request of an xspe change, as the maintainers want them. It covers the subject, the body, the branch, the PR body with its Tests section and lettered questions, and stacked pull requests. Use it before each commit, push or pull request."
---

# Commits and pull requests

The maintainers merge each pull request by rebase. Main stays linear. GitHub has no CI for xspe. The PR body is
the record of what you ran, and of each decision.

## The branch

- Start from `origin/main`: `git fetch origin && git switch -c topic origin/main`.
- Never commit to `main`, and never push to it.
- Do not merge `main` into the branch. A merge commit stops the rebase merge (PR #1, replaced by #38).
- Rebase on `origin/main` before the first push. After the push, never force-push. Fix a mistake with a new
  commit.
- A stacked pull request has the branch of another pull request as its base. When that base merges, change the
  base of the stacked pull request to `main` at once: `gh pr edit N -R scarletnx/xspe --base main`. Else GitHub
  merges it into a dead branch, and its commits never reach `main` (PR #9).

## The commit

```
area: noun phrase that tells the state after the change

The problem, with the numbers that show it. The mechanism: why the
kit did what it did. The change. The tests that ran, with counts: what
failed before the change and passes now.

Co-Authored-By: ...
```

- The subject is `area: phrase`. The area is the directory or the system: `lv2`, `isel`, `rec`, `present`, `gfx`,
  `ctil`, `tests`, `docs`, `lib`, `isa/a64`, `sys/horizon`. Join two areas with a comma: `isa/sm53, isa/sm86:`.
- The phrase tells the result, not a command: `lv2: a path's "." and ".." resolved, as LV2 does`, and
  `isel: RCC, SFL and STR matched, not written by hand`.
- Use the British forms of words (colour, licence, behaviour), as the docs do.
- Wrap the body at 72 columns.
- Never put content of a game in a message: no disassembly of a game, no dump, no file of it. You can give addresses,
  counts and the names of HLE functions.
- Stage files by name. Run `git diff --cached --stat` before the commit, and check each claim of the message
  against the staged diff.
- One commit for each change that stands alone. A fix of a review point goes in a new commit.

## The pull request

The title of a pull request with one commit is the subject of the commit. The body has these parts:

1. One line: the problem, or the step of a plan ("Step 3 of the port plan", "Stacked on #44", "Part of #50").
2. One bullet for each commit, with sub-bullets for the details.
3. `Tests`: each new test and what it checks, with counts. Then the exact list of the tests that ran, with
   their results.
   - Name each test that skipped, and why (no disc, no GPU, no `qemu-aarch64`).
   - Name each test that fails, and give its result on `main` on the same machine.
4. `For the maintainer`: each design question, with lettered options and the option that you suggest.

   ```
   For the maintainer:
   1. Where the decoder lives. (a) src/lib, in Lisp. (b) behind a defhost,
      with FFmpeg. I suggest (a): it is 400 lines and exact.
   ```

5. The footer that the session gives.

```sh
git push -u origin topic
gh pr create -R scarletnx/xspe --base main --title "area: phrase" --body-file $SCRATCH/pr.md
```

## After a review

- The maintainers decide outside GitHub, often. Record each answer in the PR body ("The maintainer chose (a)") and
  in the commit that applies it.
- Answer each review point in the PR body, point by point, with the commit or the file that holds the change.
- If the maintainer fixes the bug on `main` first, reduce the pull request to the test that fails without that fix
  (PR #43).
- Do not merge a pull request. The maintainers merge.

## Checks

- [ ] The branch has no merge commit: `git log --merges origin/main..HEAD` prints nothing.
- [ ] The tests of the area ran, and the body lists them with their results.
- [ ] New golden output: each changed line has a reason in the body.
- [ ] `docs/refs.md` has each new source, with its exact version and license.
- [ ] The README of the area and the docs agree with the change.
- [ ] No local path, no file of a game and no secret is in the diff.
