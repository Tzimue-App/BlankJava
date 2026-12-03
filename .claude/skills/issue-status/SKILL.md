---
name: issue-status
description: Show where an issue run by /implement-issue stands (sub-issues, pull requests, agent-review status, questions waiting) and what comes next. Read-only.
argument-hint: <issue-number>
allowed-tools: Bash(gh issue view*), Bash(gh pr list*), Bash(gh pr view*), Bash(git fetch*), Bash(git branch*), Bash(git log*)
---

# Status of issue $ARGUMENTS

Read-only: never edit a file, switch a branch, push, comment, label or run another skill. If `$ARGUMENTS` is not a single issue number, ask for one. The sub-issue and blocker reads of step 1 (`gh api`) still ask for a permission: `allowed-tools` has no `gh api` rule, as a wildcard narrow enough would still allow writes ([#132](https://github.com/Tzimue-App/BlankJava/issues/132#issuecomment-7374647784)).

1. Read the issue, its sub-issues and their blockers, and find the milestone and issue branches, as steps 1.2 to 1.4 of `.claude/skills/implement-issue/SKILL.md`, but take only the branch lookup of step 1.4 (on `origin`, then local, never a sub-issue branch), never its stops nor its worktree check. No issue branch: say "not started, run `/start-issue $ARGUMENTS`" and stop. An issue branch found only locally: go on, and the next action (step 4) is "local only: push it with `git push -u origin <branch>`, then run `/implement-issue $ARGUMENTS`".
2. Work out the state of each sub-issue with the table of section 2 of that skill, from the `state` and `stateReason` read in step 1 (*dropped* and *closed by hand* included; for *closed by hand* the next action, step 4, is "reopen #<n> or close it as not planned"). For an open pull request, also read its `agent-review` status (`gh pr view <pr> --json statusCheckRollup --jq '.statusCheckRollup[] | select(.context=="agent-review") | .state | ascii_downcase'`: GitHub gives it in upper case, `SUCCESS`, and the table shows it as `success`), its round comments (`### Review round`), its pause markers (`### Paused for #<m>`, `### Rounds reset`, marked comments only), and whether it is a draft. *Rounds* counts the `### Review round` comments after the last `### Rounds reset` (all of them when there is none). A pull request whose last pause marker is `### Paused for #<m>` is paused: its `need-manual` is not a question to answer.
3. Show one table:

| Sub-issue | Title | State | Pull request | Rounds | agent-review | Waits for |
|---|---|---|---|---|---|---|

   then: the issue pull request into the milestone branch, if any (draft or ready, rounds counted the same way, `agent-review`, and *paused for #<m>* when its last pause marker is `### Paused for #<m>`); the `need-manual` questions with their links; the minor questions posted for this issue on the milestone's `question` issue, found with the lookup of step 4.1 of that skill (oldest open issue labelled `question` in the milestone, pull requests excluded, read directly with no search index).
4. End with the next action, in one line: who does what (for example "merge #142", "answer the question on #143", "run `/implement-issue $ARGUMENTS`"). For a paused pull request whose #<m> has no acceptance criteria: "write the acceptance criteria of #<m> (or close it as not planned to drop it), then run `/implement-issue $ARGUMENTS`"; once #<m> is done or dropped, a section 6 question still unanswered on that pull request comes first. For a sub-issue that waits for a blocker outside the issue closed for another reason than not planned and not done (no merged pull request closing it, or none that counts; step 1.3 of that skill): "remove the blocked-by link of #<n> to #<blocker>, or close #<blocker> as not planned". For a dropped sub-issue with an open pull request (found as in step 1.5 of that skill): "close #<pr>" (the `agent-review` `failure` `dropped` that keeps it from merging is set by `/implement-issue`, never here).
