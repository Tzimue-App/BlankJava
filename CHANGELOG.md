# Changelog

## [Unreleased]

_Description: Write the summary here..._

<!--
One line per component: 0 = unchanged, 1 = major, 2 = minor, 3 = patch.
A component whose directory changed must be bumped. Over a milestone, keep the most
significant bump (a PR may raise a value, never lower it).
The project version comes from the milestone branch (vX.Y.Z-a, project X.Y.Z-alpha).
-->
Bump-api: 0
Bump-backend: 3
Bump-frontend: 0
Bump-e2e: 0

### Features

### Patches

### Bug Fixes

### Deployment & Configuration

### ChangeLog
- Claude Code configuration is committed: `CLAUDE.local.md`, `.claude/settings.local.json` and Claude Code runtime state are git-ignored, `.claude/` (worktrees included) is out of the Docker build context, `.worktreeinclude` copies `.env`, `infra/secrets/` and `docs/` into new worktrees, `.claude/README.md` describes the layout and the scenario prompts used to evaluate M1.1; M1.1 added to the issue templates' milestone list (#94)
- Root `CLAUDE.md`: checked build, test and lint commands per module, gotchas (generated code, version fields, contract first, forward-only migrations, Docker) and the issue → pull request workflow (#95)
- Path-scoped Claude rules in `.claude/rules/` (`api.md`, `backend.md`, `frontend.md`, `e2e.md`, `workflows.md`): the module conventions caught late (public routes, contract checks, import boundaries, refresh through `AuthSession`, Selenium journey structure, `pr-gate`), loaded only when Claude works on a matching file (#96)
- Shared Claude permissions in `.claude/settings.json`: check, lint, build and read-only Git/`gh` commands are allowed; `git push`, `gh pr create`, `gh issue create`, `bump_version.py --start-milestone` and volume-removing Docker commands ask; reading `.env` files (not `.env.example`), `infra/secrets/`, `*.pem` and `*.key`, editing generated code and `gh pr merge` are denied (#97)
- Claude skills `add-endpoint` (contract, Spectral, backend, public routes, slice test, check, client, in that order, with the steps of an API, backend and frontend issue) and `e2e-journey` (stack, Page Object, test, accessibility, run, *Journeys* table) in `.claude/skills/`; Claude may load them on its own for work in `api/`, `backend/` or `e2e/` (#100)
- Claude hooks in `.claude/settings.json` with scripts in `.claude/hooks/`: Prettier on edited `frontend/` files, a block on edits to existing Flyway migrations (a new `V<n>__*.sql` is allowed), and `spotlessApply` + `spotlessCheck` at the end of a turn for `backend/` and `e2e/` when a `.java` or `.gradle.kts` file changed; needs Bash and `jq` (#98)
- Claude skills in `.claude/skills/`, started by a person only (`disable-model-invocation`): `/start-issue <number>` checks readiness and creates the issue branch from the milestone branch, `/open-pr` runs the checks, updates `CHANGELOG.md` and the `Bump-` lines and asks before pushing and creating the pull request, `/draft-issue <summary>` drafts an issue from the right template and asks before filing it (#99)
- Read-only `reviewer` subagent in `.claude/agents/reviewer.md` (`Read, Grep, Glob`): checks a change against the acceptance criteria of its issue (failure paths, tests that assert behaviour, nothing unrequested, no secret or personal data) and reports file, line, a concrete situation and whether it blocks the merge; `/open-pr` calls it before the pull request is created (#101)
- Read-only `test-triager` subagent in `.claude/agents/test-triager.md` (`Read, Grep, Glob`, model `sonnet`): classifies each failure of a suite run as product bug, test bug, flaky or environment from the downloaded JUnit XML and Compose logs, with evidence, in under about 40 lines (#102)
- Read-only Claude environment auditor, started by `/audit-env [sub-scope]` only: the background `claude-env-auditor` subagent inventories `CLAUDE.md`, rules, skills, commands, agents, hooks, settings, MCP and plugins against `.claude/audit/criteria.md` and the current official docs, and writes one English report per run in the git-ignored `.audits/claude-env/`; it may delegate component cards to the read-only `claude-env-analyst` (`sonnet`); its `PreToolUse` hook `audit-write-guard.sh` limits Write and Edit to that folder, Bash to read-only commands and spawned subagents to the analyst (#122)
- Pull request suite: the backend job fails a PR that modifies, deletes, renames or retypes an applied Flyway migration in `backend/src/main/resources/db/migration/` and names each file; a new `V<n>__*.sql` passes. Covers every author and tool, unlike the Claude hook; documented in `backend/README.md` *Database migrations* (#117)
- Issue orchestration for Claude: `/implement-issue <number>` (person only) does an issue sub-issue by sub-issue in dependency order, with the new `implementer` subagent writing the code and a review loop of at most 3 rounds (`reviewer` + `/code-review`, triaged by the orchestrator, every round recorded in the pull request with the models and tokens), sets an `agent-review` commit status, triages each finding by written rules (the severity is never a reason to reject, a finding raised by both reviewers is fixed or sent to the person, every rejection is listed in the issue pull request), closes each sub-issue once merged, sends questions to `need-manual` or the milestone issue labelled `question`, ends with `/simplify`, `/code-review high` and `/security-review` on the issue pull request, and resumes from the GitHub and git state when run again; `/issue-status <number>` shows that state read-only; `/start-issue` checks sub-issues and prints the command for a run in its own worktree; the `reviewer` gives finding ids and a verdict; sub-issues and their branches in `.github/ISSUE_GUIDELINES.md`; `implementer` and `reviewer` get the `LSP` tool, with its limits (git-ignored results dropped, specs found only once one is open, stale content after shell changes) in `CLAUDE.md` *LSP tool* for every session; Eclipse files written by jdtls are git-ignored (#130)
- Sub-issue pull requests merge without a person: `.github/workflows/sub-issue-automerge.yml` enables auto-merge (squash) on a pull request from a sub-issue branch `<type>/<issue>-<sub-issue>-<slug>` into its issue branch `<type>/<issue>-<slug>`, the head issue being a sub-issue of the base issue, and refuses when no ruleset on the base requires `agent-review`; pull requests into a milestone branch, `dev`, `test` or `main` are never touched. `.github/workflows/close-merged-issues.yml` closes the issues named by `Closes #<n>` when a pull request is merged into a milestone branch, so an issue is done, and unblocks the issues it blocks, at that merge instead of when the milestone reaches `dev`. Claude may set a commit status (`gh api repos/*/statuses/*`); the REST and GraphQL merge and auto-merge calls are denied besides `gh pr merge`. Repository settings (*Allow auto-merge*, `issue-branches` ruleset) in `.claude/README.md`; `CLAUDE.md` and `.github/ISSUE_GUIDELINES.md` (*Status*, *Definition of Done*, abandoned milestone) updated (#131)
- Claude hook `format-frontend.sh` on Windows: the `if: Edit(frontend/**)|Write(frontend/**)` filter in `.claude/settings.json` never matched there (cause not confirmed); its removal landed in commit 959443b (#124), and this change documents it and confirms that the script alone keeps Prettier to `frontend/` files (not `node_modules`, `dist`, `coverage`, `.angular`); `.claude/README.md` hook table updated (#120)
- Claude environment auditor: its guard `audit-write-guard.sh` refuses any Bash word that names a path denied to `Read` in `.claude/settings.json` (read at run time, also inside `HEAD:<path>`, `--opt=<path>` and relative paths, a `/**` rule covering its folder), so `jq . .env`, `git show HEAD:infra/secrets/jwt-private.pem` and `ls infra/secrets` are blocked; a quote-aware tokenizer replaces the character blacklist (`jq '.permissions.allow | length' .claude/settings.json` passes), unquoted globs and braces, `jq` module loading and `git --no-index` are refused, and every Bash call is refused when no `Read(//...)` deny rule can be read; tested in `tests/test_audit_write_guard.py`, which `.claude/hooks/**` now triggers in CI (#123)
- Claude may not merge a pull request whatever the spelling: the `Bash` and `PowerShell` deny rules in `.claude/settings.json` now also catch `gh pr -R <repo> merge`, `gh pr --repo <repo> merge`, an environment prefix or path before `gh` (`GH_REPO=… gh pr merge`, `gh.exe`), and the GraphQL `mergeBranch` and `enqueuePullRequest` (merge queue) mutations, besides `gh pr merge`, the REST merge endpoints and the `mergePullRequest`/`enablePullRequestAutoMerge` mutations; read-only commands the skills run (`gh pr list --state merged`, `gh pr view --json mergedAt`, `git log --merges`, `gh pr checks`) stay allowed; `tests/test_claude_settings.py` checks both lists, and `.claude/README.md` *Merge rules* documents the harmless commands also denied and the gaps (`gh` aliases, nested shells, other HTTP clients) (#119)
- Secret files listed in `infra/README.md` (*Secret files*: `.env`, `infra/secrets/jwt-private.pem`, the previous public key during a rotation; `.env.example` is safe). Claude's `Read` and `Edit` deny rules now cover them at any depth and by absolute path, and every `.env*` variant except `.env.example` (`.env.bak`, `.env.E2E`, `.env~`, `.envrc`, `.env - Copy`, `.env.`, a tab or other control character after `.env`), and new `Bash` and `PowerShell` deny rules refuse `cat`, `type`, `head`, `tail`, `less`, `more`, `Get-Content`, `grep`, `sed`, `awk`, `cp`, `base64` (and `gc`, `Select-String`, `sls`, `Copy-Item`, `copy`, `cpi`) on `.env*`, `infra/secrets`, `*.pem` and `*.key`, and `git diff --no-index` outright; `tests/test_claude_settings.py` checks the rules, with and without case folding, and the `tooling` CI job now also runs when `.claude/settings.json` changes; the trade-offs (no exception in a deny rule, `cat .env.example` and some harmless commands refused, what stays uncovered) in `.claude/README.md` *Secret file rules* (#118)
- `/implement-issue` keeps the issue pull request record complete: after the last review round, the *Review history* table is rewritten and new entries are added to the *Rejected findings* list, *Open questions* and the *Evidence* `Not verified:` items in the current pull request body, the rest kept as is (`gh pr edit --body-file`); a skipped step (`/simplify`, a check, a reviewer) and each posted implementer question, with its link, appear in the round comment; each minor implementer question gets its own comment on the `question` issue, or the bucket comment of the matching finding says it covers it; at the start of a run, the issue and sub-issue titles are checked against `.github/ISSUE_GUIDELINES.md` *Titles*, and a title that does not follow it gets a proposed one the person approves (pull requests still reuse the issue title); a resumed run takes its next step from git and the last marker comment on the issue pull request; acceptance criteria the run could not check go on a `Not verified` line of the round comment and are unchecked `Not verified:` *Evidence* items, listed under *Still to do (you)* in the end-of-run report (#142)
- `/start-issue` creates the issue branch without switching to it, so the main checkout stays on its branch and any worktree (`claude -w`) can take it; it stops when the issue already has a branch (matched by issue number, locally or on `origin`), always asks to push the branch (if refused, it says the branch is local only and that `/implement-issue` needs it on `origin`, prints the push command, then stops), and prints the two ways to continue (here: `git switch` then `/implement-issue <n>`; own session: `claude -w issue-<n> "/implement-issue <n>"`) instead of asking "here or autonomous run?"; `.claude/README.md` updated (#147)
- `/implement-issue` handles pre-existing findings (already on the base branch) that the acceptance criteria do not ask to fix: never fixed in the pull request; one that prevents an acceptance criterion pauses the pull request (decision `blocking sub-issue: #<n>`, no fix pass, `agent-review` `failure`, `need-manual`, `### Paused for #<n>`) and files, under the issue, a sub-issue without acceptance criteria that blocks the unit (a blocked-by link for a sub-issue unit only), run like any sub-issue once the person writes them, after which the paused review restarts at round 1 (`### Rounds reset`); any other goes to the milestone `question` issue (decision `question: <link>`); the paused unit shows as *blocked*, also in `/issue-status`, which counts the rounds after the last reset; step 4.4 defines an open finding (triaged `fix` and not fixed); documented in `.github/ISSUE_GUIDELINES.md` *Sub-issues* (#146)
- Issue titles state the outcome, for a `fix` too (what is true once fixed; the bug goes in *Actual behaviour*): `.github/ISSUE_GUIDELINES.md` *Titles* example `fix(backend): expired JWT returns 401`, bug report title placeholder `fix(<area>): <expected behaviour>`; `tooling` (Claude Code configuration, hooks, skills, agents, repository scripts) added to the title `<area>` list in the guidelines and `/draft-issue`, so `/implement-issue` step 1.6 accepts `chore(tooling): …` titles (#158)
- `.claude/README.md` *Secret file rules*: the `PowerShell` deny rules were checked live on Windows (2026-12-01, missing files only) and are documented as working; the `PowerShell` tool does not normalise backslashes and reads the `infra\secrets` twins literally, so the twins are needed and kept; the check routine adds `Get-Content` on a missing `x.pem`, `infra\secrets\x.txt` and `infra/secrets/x.txt` (denied), on a missing `zz-infrasecrets-probe.txt` and a harmless `x.txt` (run), and isolates the `PowerShell` rules and the twins from the `Read` rules with `zz-probe.env.test` and `zz-infra\secrets-probe.txt` (denied, no `Read` rule matches them), and checks backslashes with `Write-Output gh api pulls/1/merge probe` (denied, the merge rule's positive control) and `pulls\1\merge` (runs) (#150)
- `/implement-issue` resumes after a review round that had nothing to fix: when the last marker comment is `### Review round <k>` with no finding triaged `fix` (after the last round: no `nit` triaged `fix`), there is no fix pass and no empty `### Fix round` comment, the run goes on to round k+1, or to step 7.6 if round k was the last; a sub-issue pull request in review takes its next step from the same rules, written in step 4.3 (round 1 of step 4.3, step 4.4 in place of step 7.6), so a resumed run neither starts a needless round nor skips a fix pass not done yet; when a section 6 question of that round has no answer, the run stops as in section 6 instead of going on (#157)
- Claude environment auditor: its guard `audit-write-guard.sh` refuses every path word outside the repository (`~/…`, a drive or absolute path, `..` above the root) for every allowed command, not only `git diff`; `jq` filters naming the `env` builtin or `$ENV` (a quoted key such as `."env"` or `.environment` still passes) and `jq -f`/`--from-file` in any spelling are refused; `git ls-files` refuses `-x`, `-X`, `--exclude`, `--exclude-from` and `--exclude-per-directory` in any spelling, so a negated pattern can no longer list git-ignored secret files; more than 64 `=` and `:` in the checked arguments are refused, so a long word cannot run the guard past its hook timeout; the check is textual and does not follow links; the auditor prompt lists these refusals and reads the user level `~/.claude/` with Read and Glob only; `.claude/README.md` auditor section and `tests/test_audit_write_guard.py` updated (#155)
- Claude may not create or import a `gh` alias: new `Bash` and `PowerShell` deny rules in `.claude/settings.json` refuse `gh alias set` (`--shell` included) and `gh alias import`, which could hide `gh pr merge` behind an alias (`gh alias set pm 'pr merge'`, then `gh pm 12`); `gh alias list` and `gh alias delete` stay allowed; `tests/test_claude_settings.py` checks both lists; `.claude/README.md` *Merge rules* moves alias creation and import to what is denied and keeps existing aliases, the `gh` config file and `gh` extensions as not covered (#152)
- `/implement-issue` says how to resume when the issue branch is not usable: local only, it stops before any change, names the branch and prints `git push -u origin <branch>` (it never pushes it itself); checked out in another worktree, it stops, names that worktree's path and prints `git switch -` to run there once any session there has stopped and its changes are stashed with `git stash push -u`, never committed on the issue branch (`git switch --detach` if that fails; `git worktree prune`, after `git worktree unlock <path>` for a locked one, when the worktree's folder was deleted); with no branch at all it still says `/start-issue <n>` creates it; a sub-issue branch `<type>/<n>-<m>-<slug>` is never taken for the issue branch; `/issue-status` only reports a local-only issue branch (push it, then rerun), without stopping; `.claude/README.md` says that a `claude -w` session starts on a branch made from `dev`, and when `/implement-issue` switches to the issue branch (step 7.1, or before working when the issue has no sub-issues) (#148)
- Claude hooks match the `file_path` of an `Edit` or `Write` case-insensitively on Windows: when `cygpath` is available, `relative_target` in `.claude/hooks/lib.sh` compares the project root on a lower-cased key and `protect-migrations.sh` and `format-frontend.sh` match their patterns on one (`path_key`), while the relative path keeps its original case (to reach the file, in a case-sensitive folder too, and in messages), so `protect-migrations.sh` blocks an existing migration reached with a lower-case root or another folder case (`Backend/…`), `format-frontend.sh` formats a frontend file named in another case and the auditor may write to `.audits/claude-env/` (that exact folder case) whatever the root's case; without `cygpath` (Linux, macOS) matching stays case-sensitive; `tests/test_hook_paths.py`, `.claude/README.md` *Hooks* (#151)
- `/implement-issue` always sends minor questions, and pre-existing findings that block no acceptance criterion, to the milestone issue labelled `question`: when the milestone has none, it creates one titled `Questions` (oldest one used if there are several), with the role and the review convention of the issue in its body (`.claude/skills/implement-issue/question-issue.md`), and says so in the run report; the fallback that kept them for an *Open questions* section of the issue pull request, which never reached it, is removed (#156)

---

## [v0.2.0-alpha] - 2026-11-10

# blankjava - Alpha v0.2.0-alpha

> [!WARNING]
> **Status: Alpha.** Development build for internal integration testing.

**Components:** api `0.2.0` (updated) · backend `0.2.0` (updated) · frontend `0.2.0` (updated) · e2e `0.2.0` (updated)

### Features
- Accounts API contract: `register`, `login`, `refresh`, `logout` (`/auth/*`) and `getCurrentUser` (`GET /users/me`), with the refresh cookie as a `refreshCookie` security scheme, `Set-Cookie` and `Cache-Control: no-store` headers, field-level validation errors (`ValidationProblem`, codes `required`, `invalid_format`, `too_short`, `too_long`, `compromised_password`), `409` `email_taken`, `403` on a missing or foreign `Origin`, and an example for every response (#28)
- Backend security foundation: every route needs a valid access token except an explicit list of public routes (auth, `client-logs`, health and info, Swagger UI in `dev`), a test fails if a route becomes public by accident; RS256 access tokens signed with a key set loaded from PEM files (RSA ≥ 3072 bits, `kid` thumbprints, previous keys accepted during a rotation), checked for `iss`, `aud`, `sub` and expiry; `401`/`403` as Problem Details with `traceId` and `WWW-Authenticate`; public routes ignore an expired `Authorization` header (#37)
- Registration `POST /api/auth/register`: e-mail trimmed and lower-cased, display name 2–50 code points, password 15–64 code points after NFKC and not in an offline list of 5,328 breached passwords (SecLists, MIT), Argon2id hash (`{argon2}`, 19 MiB, 2 iterations); `201` with the session (access token, `refresh_token` cookie `HttpOnly; Secure; SameSite=Strict; Path=/api/auth`, 7 days, stored as a SHA-256 hash) and `Cache-Control: no-store`; every `400` is a `ValidationProblem` with a `code` per field; `409` `email_taken`, also when two registrations race; `user.registered` audit event. (#29)
- Sessions: `POST /api/auth/login` (same `401` body for an unknown e-mail, a wrong password or a 3-character one, dummy hash for unknown e-mails, hash re-encoded when its cost is below the configuration), `refresh` (strict rotation in the same token family, row-locked so a cookie works once even under concurrent requests; `401` clears the cookie) and `logout` (`204`, idempotent, cookie cleared); `refresh` and `logout` require an allowed `Origin`, a missing one is `403`; `Cache-Control: no-store` on token responses; audit events `auth.login.succeeded`, `auth.login.failed` (masked e-mail), `auth.logout` (#30)
- Current user `GET /api/users/me`: the access token owner's `id`, `email`, `displayName` and `createdAt`, read from the database; the user comes from the token's `sub` only; a valid token whose account was deleted is a `401` like an invalid token; `user.id` in the logging context of every authenticated request and on its access log line (#31)
- Frontend session handling in `core/auth/`: `AuthSession` keeps the access token in memory only (never Web Storage or cookies) with `currentUser` and `isAuthenticated` signals; the session is restored from the refresh cookie at startup (anonymous without one, no error); `authInterceptor` adds the bearer token to `/api/**` except `/api/auth/**`, refreshes once for concurrent `401`s and retries once, and sends the user to `/login?returnUrl=…` when that fails; refreshes run one at a time across tabs inside the Web Lock `blankjava-auth-refresh`; `authGuard` and `anonymousGuard` (#32)
- Register page `/register` (lazy `accounts` feature, `anonymousGuard`): e-mail, display name, password and confirmation checked with the backend's rules (`shared/validators`, lengths in code points, password counted after NFKC with a live counter), show/hide password, `autocomplete` hints, pasting allowed; server field errors under their field (`compromised_password`, `email_taken`…), other failures as a banner with the trace id; on success the session opens and the user goes to a same-site `returnUrl` or `/me` (#33)
- Login page `/login` (`anonymousGuard`): e-mail and password only required, one generic message on `401` whatever was wrong, password cleared after a refusal, other failures as a banner with the trace id; *Log out* in the header while logged in: revokes the refresh cookie inside the refresh Web Lock, forgets the session even when the backend is unreachable, goes to `/login`; `returnUrl` must also resolve to the application once tabs and new lines are removed (#34)
- Profile page `/me` (`authGuard`): display name, e-mail and registration date in the browser's language, read from `GET /api/users/me` on every visit; loading state, error banner with the trace id and *Try again*; `/` now redirects to `/me` or `/login`, replacing the M0 home placeholder (#35)
- Selenium journeys of the accounts (`@Tag("accounts")`): register, login and logout, profile and root redirect, and the session (reload, two tabs reloading together, logout in one tab ending the other, refused access token renewed and retried); axe-core scan of the register, login and profile pages (WCAG 2.1 A/AA, fails on serious or critical violations; `com.deque.html.axe-core:selenium` 4.14.0); test users registered through the API (#45)

### Patches
- Contract: `RegisterRequest.email` loses `format: email`, which made the generated `@Email` reject an address with surrounding spaces before the backend trims it (#29)
- Backend `400` validation errors carry the contract's `code` per field (`required`, `invalid_format`, `too_short`, `too_long`) instead of a free-text message only (#29)
- Contract response validator in the backend tests: no longer adds `additionalProperties: false` to schemas that do not declare it, which made it reject every `ValidationProblem` (`allOf`) (#29)
- Selenium `SmokeTest`: `/` now leads to the login page (#35), so the smoke journey checks that instead of the removed M0 home heading; `HomePage` replaced by `AppFrame` (#45)
- Selenium suite: its HTTP client (test users, report header) trusts only the stack's certificate, given by `E2E_TLS_CERT` (the `certs` volume, mounted read-only into the `e2e` service), instead of accepting any certificate; hostname verification stays on (code scanning alert #3) (#51)
- Backend `401`/`403` Problem Details from the security filter chain are built as a `ProblemDetail` and serialized by the application's Jackson mapper instead of a string template; same fields and values; `instance` is the request path as received, left out when it is not a valid URI reference (code scanning alert #4) (#52)
- Backend log masking: the e-mail pattern is bounded to the RFC 5321 lengths (local part 64, domain 253), so masking a text is linear in its length instead of quadratic on a text without `@`; addresses within those limits are masked as before, a longer local part from its last 64 characters; the timing guard now uses a 100,000-character text (#59)

### Bug Fixes
- Backend `400` and `500` Problem Details now always include `type` (`about:blank`), which the contract requires; Spring left it out (found by the contract response validator of #37) (#37)
- Release tooling: back-merges into `dev` (test → dev, main → dev) keep `dev`'s project version, so an open milestone branch no longer conflicts with `dev` or loses its `X.Y.Z-a` version when `dev` is merged into it; a conflict on the version alone is resolved automatically; `--start-milestone` fast-forwards `dev` from `origin` first; `v0.2.0-a` back to `0.2.0-a` (#54)

### Deployment & Configuration
- JWT signing key: `infra/secrets/jwt-private.pem` mounted read-only into the backend by `compose.yaml` (git-ignored, excluded from Docker build contexts); CI takes it from the `JWT_PRIVATE_KEY` repository secret, or generates a throw-away key on fork and Dependabot PRs; the backend refuses to start without a valid key and names the file. Key creation, CI secret and rotation procedure in `infra/README.md` (#37)
- `BLANKJAVA_ALLOWED_ORIGINS` (default `https://localhost,https://frontend`): origins accepted on the session cookie endpoints (#37)
- Pull request suite: the `docker-build` job fails if a backend or frontend image contains a private key (#37)
- Database migration `V2__accounts.sql`: tables `app_user` and `refresh_token` with their indexes (#29)
- Password hashing cost `blankjava.security.password.argon2.*` (defaults 19 MiB, 2 iterations, parallelism 1; how to tune it in `backend/README.md`) and refresh-token lifetime `blankjava.security.refresh-token.lifetime` (7 days); new dependency Bouncy Castle `bcprov-jdk18on` 1.86 (#29)
- Nightly refresh-token purge (03:30, `blankjava.security.refresh-token.purge-cron`): deletes tokens expired or revoked for more than 7 days (`purge-after`); ShedLock 7.10.1 with the `shedlock` table of `V3__shedlock.sql` runs it on one instance; `blankjava.scheduling.enabled=false` turns scheduled jobs off (#30)
- Backend tests: responses checked against `api/openapi.yaml` with `ContractValidation.matchesContract()` (swagger-request-validator 2.44.9) (#37)
- Project version and tags spell out their stage: `X.Y.Z-alpha` (`dev`), `X.Y.Z-beta` (`test`), `X.Y.Z` (`main`) in the root `package.json` (never with a `v`), tags and GitHub releases `vX.Y.Z-alpha`, `vX.Y.Z-beta`, `vX.Y.Z`, Docker images tagged e.g. `0.2.0-beta` and built on `v*-beta` tags; component versions unchanged; milestone branches keep the name `vX.Y.Z-a`; the `v0.1.0-a`/`v0.1.0-b` tags and changelog blocks stay as they are and are still read (#54)
- Push and pull request suites: `dorny/test-reporter` writes the backend, backend integration, frontend and release-script reports to the job summary instead of check runs, which sometimes stayed pending forever after a `404` from GitHub; failed tests still fail the job; `checks: write` permission removed (#59)

---

## [v0.1.0-b] - 2026-11-05

# blankjava - Beta v0.1.0-b

> [!IMPORTANT]
> **Status: Beta.** Stabilised test build.

**Components:** api `0.1.0` (updated) · backend `0.1.0` (updated) · frontend `0.1.0` (updated) · e2e `0.1.0` (updated)

### Features
- Test reports on every pull request: backend Allure single-file report (unit, slice and integration tests combined), frontend Vitest HTML report, release-script pytest HTML report; a check per suite (`dorny/test-reporter`) annotates failures inline, and a sticky comment links all three reports with pass/fail/skipped totals (#19)
- Selenium suite (`e2e/`): JUnit 6 + Selenium 4.51 against the running stack, Page Objects, a screenshot after every test (plus console log and page source on failure), a single-file Allure report with the project and component versions as its environment header; one smoke test (home page loads over HTTPS, footer shows the backend version) (#7)
- Frontend skeleton: Angular 22 workspace with lazy-loaded features, Material 3 shell, not-found page, footer with release, frontend, backend and API versions, runtime `/config.json` (#4)
- Backend skeleton: Spring Boot 4.1 on Java 25, Flyway baseline, RFC 9457 errors with `traceId`, `/actuator/health` and `/actuator/info` (backend, release and contract versions) (#3)
- `POST /api/client-logs`: browser log events (max 20 entries, 8 KB) written to the backend logs (#6)
- API contract skeleton `api/openapi.yaml` (OpenAPI 3.1): shared `Problem` schema (RFC 9457 with `traceId`), standard error responses, `bearerAuth` scheme (#2)

### Bug Fixes
- Release script: linear-time parsing of the OpenAPI `info.version` (code scanning alert #1, #9)
- Backend build: contract version read correctly from a Windows (CRLF) checkout (#16)
- Nginx re-resolves `backend` on every request instead of caching its address once at startup; recreating the backend container no longer leaves Nginx proxying to a dead IP until it is itself restarted (found while developing #7) (#7)
- Selenium suite: `e2e/build` is created by the runner before Compose first bind-mounts it, so it is runner-owned instead of root-owned (the `e2e` container runs as root); collecting the Compose logs and generating the Allure report no longer fail with *Permission denied* after the tests themselves pass (found while verifying #8) (#8)

### Deployment & Configuration
- Push suite, pull request suite with diff coverage, Selenium suite with Allure report for reviewers
- Push and pull request suites: `dorny/test-reporter` inline check per suite (backend, backend integration, frontend, release script); pull request suite also publishes the full Allure/Vitest/pytest-html reports and a sticky comment with totals (#19)
- Milestone branch flow (vX.Y.Z-a), releases vX.Y.Z-a (dev) → vX.Y.Z-b (test) → vX.Y.Z (main) with back-merges
- Issue templates, pull request template, issue guidelines, GitHub setup checklist, roadmap
- Release script tests run by a `tooling` job in the push and pull request suites, required through `pr-gate` (#9)
- 10-minute timeout on the release and start-milestone workflows (#9)
- Issue status tracked on the Project board only; `status:` labels removed from the issue templates and guidelines (#10)
- Structured logging: ECS JSON logs, one W3C trace id from the browser through Nginx to the backend (also in every error response), JSON access logs, masked e-mails, `SECURITY_AUDIT` logger, browser errors sent to `POST /api/client-logs`; `observability` profile with Grafana Alloy, Loki (14 days) and Grafana (#6)
- Local stack `compose.yaml`: PostgreSQL 18, backend, Nginx with TLS (self-signed certificate generated once), HTTP to HTTPS redirect, `/api` and `/actuator/info` reverse proxy, security headers, real client IP behind the proxy, rotated container logs; guide in `infra/README.md` (#5)
- `compose.yaml` profiles `e2e` (selenium) and `e2e-runner` (e2e): `docker compose --profile e2e up --build --wait && docker compose --profile e2e run --build --rm e2e` runs the suite against the full stack; guide in `e2e/README.md` (#7)
- Frontend quality gates: angular-eslint with enforced folder boundaries, Prettier, Vitest coverage 80 % statements / 70 % branches over all source files; non-root Nginx image built from the repository root; frontend diff coverage now matched against repository paths (#4)
- Backend quality gates: Spotless (palantir-java-format), Error Prone, JaCoCo 80 % lines / 70 % branches, Testcontainers integration tests in `check`; layered non-root Docker image built from the repository root (#3)
- Contract checks in CI with pinned tools: Spectral 6.17.0 with the project ruleset (push and PR suites), openapi-generator 7.26.0 and ng-openapi-gen 1.1.0 must accept the contract (PR suite) (#2)

### ChangeLog
- Technical analysis v3.2

---

## [v0.1.0-a] - 2026-11-03

# blankjava - Alpha v0.1.0-a

> [!WARNING]
> **Status: Alpha.** Development build for internal integration testing.

**Components:** api `0.1.0` (updated) · backend `0.1.0` (updated) · frontend `0.1.0` (updated) · e2e `0.1.0` (updated)

Project foundation: technical analysis, delivery process, GitHub workflows and issue templates.

### Features
- Test reports on every pull request: backend Allure single-file report (unit, slice and integration tests combined), frontend Vitest HTML report, release-script pytest HTML report; a check per suite (`dorny/test-reporter`) annotates failures inline, and a sticky comment links all three reports with pass/fail/skipped totals (#19)
- Selenium suite (`e2e/`): JUnit 6 + Selenium 4.51 against the running stack, Page Objects, a screenshot after every test (plus console log and page source on failure), a single-file Allure report with the project and component versions as its environment header; one smoke test (home page loads over HTTPS, footer shows the backend version) (#7)
- Frontend skeleton: Angular 22 workspace with lazy-loaded features, Material 3 shell, not-found page, footer with release, frontend, backend and API versions, runtime `/config.json` (#4)
- Backend skeleton: Spring Boot 4.1 on Java 25, Flyway baseline, RFC 9457 errors with `traceId`, `/actuator/health` and `/actuator/info` (backend, release and contract versions) (#3)
- `POST /api/client-logs`: browser log events (max 20 entries, 8 KB) written to the backend logs (#6)
- API contract skeleton `api/openapi.yaml` (OpenAPI 3.1): shared `Problem` schema (RFC 9457 with `traceId`), standard error responses, `bearerAuth` scheme (#2)

### Bug Fixes
- Release script: linear-time parsing of the OpenAPI `info.version` (code scanning alert #1, #9)
- Backend build: contract version read correctly from a Windows (CRLF) checkout (#16)
- Nginx re-resolves `backend` on every request instead of caching its address once at startup; recreating the backend container no longer leaves Nginx proxying to a dead IP until it is itself restarted (found while developing #7) (#7)
- Selenium suite: `e2e/build` is created by the runner before Compose first bind-mounts it, so it is runner-owned instead of root-owned (the `e2e` container runs as root); collecting the Compose logs and generating the Allure report no longer fail with *Permission denied* after the tests themselves pass (found while verifying #8) (#8)

### Deployment & Configuration
- Push suite, pull request suite with diff coverage, Selenium suite with Allure report for reviewers
- Push and pull request suites: `dorny/test-reporter` inline check per suite (backend, backend integration, frontend, release script); pull request suite also publishes the full Allure/Vitest/pytest-html reports and a sticky comment with totals (#19)
- Milestone branch flow (vX.Y.Z-a), releases vX.Y.Z-a (dev) → vX.Y.Z-b (test) → vX.Y.Z (main) with back-merges
- Issue templates, pull request template, issue guidelines, GitHub setup checklist, roadmap
- Release script tests run by a `tooling` job in the push and pull request suites, required through `pr-gate` (#9)
- 10-minute timeout on the release and start-milestone workflows (#9)
- Issue status tracked on the Project board only; `status:` labels removed from the issue templates and guidelines (#10)
- Structured logging: ECS JSON logs, one W3C trace id from the browser through Nginx to the backend (also in every error response), JSON access logs, masked e-mails, `SECURITY_AUDIT` logger, browser errors sent to `POST /api/client-logs`; `observability` profile with Grafana Alloy, Loki (14 days) and Grafana (#6)
- Local stack `compose.yaml`: PostgreSQL 18, backend, Nginx with TLS (self-signed certificate generated once), HTTP to HTTPS redirect, `/api` and `/actuator/info` reverse proxy, security headers, real client IP behind the proxy, rotated container logs; guide in `infra/README.md` (#5)
- `compose.yaml` profiles `e2e` (selenium) and `e2e-runner` (e2e): `docker compose --profile e2e up --build --wait && docker compose --profile e2e run --build --rm e2e` runs the suite against the full stack; guide in `e2e/README.md` (#7)
- Frontend quality gates: angular-eslint with enforced folder boundaries, Prettier, Vitest coverage 80 % statements / 70 % branches over all source files; non-root Nginx image built from the repository root; frontend diff coverage now matched against repository paths (#4)
- Backend quality gates: Spotless (palantir-java-format), Error Prone, JaCoCo 80 % lines / 70 % branches, Testcontainers integration tests in `check`; layered non-root Docker image built from the repository root (#3)
- Contract checks in CI with pinned tools: Spectral 6.17.0 with the project ruleset (push and PR suites), openapi-generator 7.26.0 and ng-openapi-gen 1.1.0 must accept the contract (PR suite) (#2)

### ChangeLog
- Technical analysis v3.2

---
