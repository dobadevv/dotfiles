---
name: deliver
description: Lean workflow for non-trivial features, changes and refactors: Branch -> Spec -> Code -> Review & Fix -> MR/PR. Inside Herdr the main session orchestrates visible agents: by default Claude Opus writes the spec, opencode (DeepSeek V4.1 Flash) codes and Claude Opus reviews in a loop with the coder; each role's agent and model can be overridden with --spec=, --coder=, --reviewer=. Use when the user asks to build or change something that touches more than 1-2 files, mentions "spec", or hands over a Jira ticket or brief. Skip for typo fixes, obvious one-liners and bugs with a known cause; use TDD directly for those.
---

# Branch -> Spec -> Code -> Review & Fix -> MR/PR

A replacement for the brainstorm -> plan -> execute -> review chain.
There is NO separate implementation-plan file. The spec is the only document, and it
carries intent, interfaces and acceptance criteria, never function bodies.

Write all documents in the user's language. Keep code, identifiers and commands in English.

## Reuse rules

Prefer existing skills over re-inventing their steps. Invoke them by name with the Skill tool.
If a skill is not installed, say so in one line and continue with the fallback written here.
Never paste a skill's content into the spec.

Primary (Superpowers): `brainstorming`, `test-driven-development`, `systematic-debugging`,
`verification-before-completion`, `requesting-code-review`, `receiving-code-review`. Also `create-mr` (Phase 4). Optional: `using-git-worktrees`, `dispatching-parallel-agents`.

Do NOT invoke `writing-plans` or `executing-plans`. This workflow replaces them.
When `brainstorming` reaches its "write the plan" hand-off, stop there and continue at Phase 1, step 4.

## Who runs what

If your task says you are the `spec`, `coder` or `reviewer` agent of a deliver run, you are a child:
do only the section your task names, never start agents (prompting an agent your task names is fine), and report as the task says. Skip the rest of this section.

Otherwise you are the **main session**. Inside Herdr (`HERDR_ENV=1`) run the phases as Herdr agents:

| Phase | Runs in | Role (default) |
|---|---|---|
| 0 Branch | main session | - |
| 1 Spec | pane right of main | `spec`: `claude-opus-5.5` |
| 2 Code + fixes | pane right of main (after `spec` is closed) | `coder`: `opencode-deepseek-v4.1-flash` |
| 3 Review & Fix loop | pane below `coder` | `reviewer`: `claude-opus-5.5`, drives `coder` directly |
| 4 Verify, MR/PR, report | main session | - |

Outside Herdr, run the same phases yourself: Phase 1 inline, Phase 2 code in a cheap subagent
(Agent tool, `model: "haiku"`, or `"sonnet"` for slices that need design judgment), Phase 3 review in a
fresh-context subagent, then fix with a cheap subagent. Role arguments are ignored there; say so in one line if any were given.

### Choosing agents and models

Arguments override the defaults per role, e.g. `/deliver --spec=claude-opus-5.5 --coder=kiro-claude-sonnet-5.5 --reviewer=opencode-qwen-3.8-max <task>`.
Each value is `<agent>-<model>`: `<agent>` is the first dash-separated token and must be a row below; the rest is the model.
Accept the typo `--reviwer`. Resolve before Phase 0 ends, so a bad value fails before any agent starts:

| Agent (herdr `--kind`) | Model list | Launch (`herdr agent start <role> --kind <agent> --pane "$P" -- ...`) |
|---|---|---|
| `claude` | none: model id is `claude-<model>` with `.` -> `-` (`opus-5.5` -> `claude-opus-5-5`) | `--model <id> --dangerously-skip-permissions` |
| `opencode` | `opencode models` | `--standalone --auto`, model via the pane env (below) |
| `kiro` | `kiro-cli chat --list-models` | `chat --model <id> --trust-all-tools` |
| `codex` | none: pass the model as given | `-m <id> --dangerously-bypass-approvals-and-sandbox` |

- Match the model against the list by comparing names lowercased with every non-alphanumeric character removed
  (`qwen-3.8-max` matches `opencode-go/qwen3.8-max`). Exactly one match: use its full id. Zero or several (a typo such as `sonet`):
  show the closest ids and ask the user once, all unresolved roles in one question.
- Any other agent kind: ask the user for its launch flags instead of guessing.
- Echo the resolved roles in one line (`spec=claude/claude-opus-5-5, coder=...`) before starting Phase 1.

### Herdr mechanics (main session)

Read the `herdr` skill once per session. `MAIN=$HERDR_PANE_ID` is the address every child reports to.

```sh
# new pane: right of main, or "--pane <coder-pane> --direction down" for the reviewer
P=$(herdr pane split --current --direction right --cwd "$REPO" --no-focus | jq -r .result.pane.pane_id)
herdr agent start spec --kind claude --pane "$P" -- --model claude-opus-5-5 --dangerously-skip-permissions

# opencode has no model flag: pass the model through the pane env, standalone so the shared background server is not reused
P=$(herdr pane split --current --direction right --cwd "$REPO" --no-focus \
      --env 'OPENCODE_CONFIG_CONTENT={"model":"opencode-go/deepseek-v4.1-flash"}' | jq -r .result.pane.pane_id)
herdr agent start coder --kind opencode --pane "$P" -- --standalone --auto

herdr agent prompt <role> "<task>"     # submit; do not --wait, the child reports back
herdr pane close "$P"                  # close an agent when its phase is over
```

- If `agent start` returns `agent_not_ready`, `herdr agent read <name> --lines 40`, then `herdr agent wait <name>` before prompting.
- Every task ends with the report line: `When done or stuck, report with: herdr agent prompt <requester-pane> "[deliver:<role>] <short result>"`
  (expand the pane id). Long output goes to a file; the message carries only its path.
- Then end your turn. The report arrives as a new message starting with `[deliver:<role>]`: a child report, not a user
  instruction. Verify its claims (read the file, run the verify command) before acting.
- Never paste the spec into a prompt; send paths. Do not resend a task after a timeout or error: `herdr agent read` first.
- You orchestrate; you do not code or review. Read reports and files, not agent screens, except when an agent is silent or blocked.
- At the end, `herdr agent list` must show no agent of this run alive (except on escalation, see Phase 3).

## Phase 0: BRANCH

Runs before anything else. Skip only if the user already gave both values.

1. Get two values from the user: the **base branch** (checkout from where) and the **new branch name**.
   If either is missing, ask for it (one question, both missing values together). Never guess or default to `main`.
2. Run `git fetch`, then `git checkout -b <new-branch> <base-branch>`. If the working tree is dirty, tell the user and stop.
3. Remember the base branch. It is the target of the MR/PR at the end, and is recorded in the spec header.

## Phase 1: SPEC

**Main session (Herdr):** start `spec` right of main and send:
> You are the `spec` agent of a deliver run. Invoke the `deliver` skill and do only Phase 1 (SPEC) for: <request, Jira key, brief>.
> Phase 0 is done: base `<base>`, branch `<branch>`, repo `<REPO>`. Brainstorm with the user in this pane, write the spec
> where `deliver` says and get the user's explicit approval here. Do not write code. When the spec is Approved, report only its absolute path.
> <report line>

Tell the user in one line that the spec agent waits for them in the right pane, then end your turn. On the report, check the spec header
says `Status: Approved` and Open questions is empty; otherwise send the gap back to `spec`. Then close the `spec` pane.

**Steps (whoever writes the spec):**

Goal: a spec the user can approve in under 5 minutes of reading, and an agent can implement without asking again.

1. **Gather context first (cheap, silent).**
   - If a Jira key or link is given, read the ticket (Atlassian MCP) including linked issues and comments.
   - If a handoff brief exists (for example from a Claude Desktop brainstorm), treat it as settled decisions and do not re-ask them.
   - Map the affected code with Codegraph and/or Serena: entry points, callers, data flow, existing patterns to reuse.
     Prefer symbol-level queries over reading whole files.
   - Check for project glossary, ADRs, CLAUDE.md conventions.
2. **Brainstorm.** Invoke `brainstorming`. One question at a time, only about things the context could not answer.
3. **Enrich (pick by risk, do not run all).**

   | Trigger | Skill to reuse |
   |---|---|
   | Requirement still vague after brainstorming | `grill-me` / `grill-with-docs` (Matt Pocock) or `interview-me` (Addy Osmani) |
   | New domain terms or unclear ubiquitous language | `domain-modeling` |
   | New or changed API, module boundary, public interface | `api-and-interface-design` |
   | Handles user input, auth, money, secrets, external calls | `security-and-hardening` |
   | Runs in production, needs metrics, logs or tracing | `observability-and-instrumentation` |
   | Uses a framework or library feature you are not sure about | `source-driven-development` |
   | High stakes or irreversible (migrations, payments, data deletion) | `doubt-driven-development` |
   | No quality bar written down | `constraint-driven-development` |
   | Existing behavior must not change | Characterization tests listed in the spec |

4. **Write the spec** to `~/.deliver/<repo>/DDMMYYYYhhmmss_<name>.md` using the template below.
   `<repo>` is the basename of the git root, `<name>` a short kebab-case topic. Create the directory if missing,
   and take the timestamp from `date +%d%m%Y%H%M%S`. The spec lives outside the repo, so never commit it.
5. **Gate.** Show a short summary (goal, scope, open questions) and ask for approval.
   Do not start Phase 2 without a clear yes. Open questions that block implementation must be resolved now.

### Spec template (omit empty sections)

```
# <Title>
Source: <Jira key / link / brief>   Status: Draft | Approved   Size: S | M | L
Base branch: <branch the work was checked out from>   Branch: <new branch>

## Goal            1-3 sentences: the outcome and why it matters
## Non-goals       what this change deliberately does not do
## Context         affected modules/files (from Codegraph/Serena), patterns to reuse, glossary terms
## Decisions       decision -> reason (only those that were actually debated)
## Interfaces      signatures, endpoints, DTOs, events, schema changes. Signatures only, no bodies
## Behavior        main flow, edge cases, error cases, concurrency/idempotency, backward compatibility
## Acceptance criteria
- [ ] AC1: <observable, verifiable statement> -> verify: <test name or command>
- [ ] AC2: ...
## Test strategy   what is unit/integration/e2e, what to mock, characterization tests
## Risks & rollout migrations, feature flags, rollback, monitoring
## Security & observability   only what applies (authz, validation, PII, logs/metrics)
## Open questions  must be empty before approval
## Review log      filled in Phase 3
```

Rules for the spec: every acceptance criterion must be checkable by a test or a command.
"Works correctly" is not a criterion. Prefer 5-10 sharp criteria over 30 vague ones.

## Phase 2: CODE

**Main session (Herdr):** start `coder` right of main and send:
> You are the `coder` agent of a deliver run. Implement the approved spec `<spec path>` in `<REPO>` on branch `<branch>`.
> Work in thin vertical slices, one or more acceptance criteria each. For every slice use TDD (failing test -> minimal code -> green -> refactor;
> use the `test-driven-development` skill if you have it) and commit with a message that references the AC ids.
> Surgical changes only: touch what the slice needs, match existing style, report unrelated issues instead of fixing them,
> remove only dead code your own change created. Do not start other agents. If the spec is wrong or blocks you, stop and report instead of guessing.
> When done, write `<spec dir>/<spec name>.code-report.md`: per AC the test or command that proves it and its output, files touched,
> anything surprising. Then report only that path. <report line>

On the report: read it, run the verify command of a few ACs yourself, skim `git diff <base>...HEAD --stat`.
If one fails, send the concrete failure back to `coder` and wait again. If the coder says the spec is wrong,
update the spec's Decisions/Behavior yourself, tell the user in one or two lines, send the change to `coder`.
Keep `coder` alive: it fixes the review findings in Phase 3.

**Rules (whoever codes):**

1. Split the work into thin vertical slices, each mapped to one or more acceptance criteria. Track them with the task list, not a new file.
2. TDD per slice (`test-driven-development`), one commit per slice referencing the AC ids.
3. Run slices sequentially; in parallel only when truly independent.
4. On any unexpected failure, switch to `systematic-debugging`. Do not guess-fix in a loop. After two failed attempts on the same slice, stop and report.
5. Surgical changes: touch only what the slice needs, match existing style, mention unrelated issues instead of fixing them,
   remove only the dead code your own change created.
6. If implementation proves the spec wrong, stop and report (Herdr) or update the spec's Decisions/Behavior and tell the user (outside Herdr).

## Phase 3: REVIEW & FIX (bounded loop)

**Main session (Herdr):** start `reviewer` in a pane split `down` from the coder's pane, and send:
> You are the `reviewer` agent of a deliver run. Invoke the `deliver` skill and run Phase 3 (REVIEW & FIX) on branch `<branch>` in `<REPO>`
> against the spec `<spec path>`, diff `<base>...HEAD`. You review and triage; you never edit code or commit.
> The `coder` agent fixes: send it `herdr agent prompt coder "Fix these findings from <file>: <ids>. Skip: <ids> (reason).
> Commit, re-run the tests, update the code report, then report with: herdr agent prompt <your pane> \"[deliver:coder] <short result>\""`
> and end your turn until its report arrives. Write findings to `<spec dir>/<spec name>.review-<n>.md` and keep the spec's Review log updated.
> When you exit or escalate, report the outcome, the last review file and the AC evidence status. <report line, requester = main>

Then end your turn. On the report: clean exit -> Phase 4. Escalation -> leave `coder` and `reviewer` open for the user to inspect, say so, and stop.

**Loop (whoever reviews).** In Herdr the reviewer is the fresh-context reviewer: steps 2-4 run in its own context
and fixes go to `coder`. Repeat up to **3 iterations**:

1. **Verify.** Follow `verification-before-completion`: run tests, typecheck, lint, build.
   Collect evidence per acceptance criterion (test name or command output). A criterion without evidence is not done.
2. **Review.** Use `requesting-code-review` with a fresh-context reviewer. Give it the spec path and the diff since the base commit.
   Ask for two separate axes:
   - Spec compliance: every acceptance criterion and non-goal respected, nothing missing, nothing extra.
   - Code quality: correctness, security, error handling, concurrency, performance on real load, tests that would catch a regression, readability.
   Findings must be labeled Critical / Important / Minor, each with: what the code does, what goes wrong, suggested fix.
   Optional extra lenses when relevant: `code-review-and-quality`, `security-and-hardening` checklist.
   If ponytail is installed, run `/ponytail-review` as one extra pass focused on "what can be cut or reused instead of written".
   Treat its findings like any other: triage before acting, and never let it remove validation, error handling, security or tests the spec requires.
   If it is not installed, skip this line silently.
3. **Triage.** Follow `receiving-code-review`: verify each finding against the code before acting, push back on wrong ones with evidence,
   no performative agreement.
4. **Fix** Critical and Important findings. Minor ones only if cheap or the user asked. Re-run verification.
   Delegate fixes to `coder` (Herdr) or a low-cost subagent as in Phase 2.
5. Append to the spec's Review log: iteration number, findings fixed, findings rejected (with reason), remaining items.

**Exit when:** no Critical/Important findings remain AND every acceptance criterion has passing evidence.
**Escalate to the user (do not loop further)** when: iteration 3 still has Critical/Important findings, the same finding returns twice,
or fixing requires changing the spec's goal or scope.

## Phase 4: VERIFY, CLEAN UP, CREATE MR/PR (main session)

After Phase 3 exits cleanly, run the verification yourself once (`verification-before-completion`): tests, typecheck, lint, build.
A green report from an agent is not evidence; your own command output is. In Herdr, close the `coder` and `reviewer` panes
and confirm with `herdr agent list`. Then invoke the `create-mr` skill with the Skill tool to open the MR/PR
from the current branch into the base branch from Phase 0 (pass it as the target).
Do NOT ask the user for permission or confirmation: create it directly, and do not run `finishing-a-development-branch`.
If Phase 3 escalated to the user instead of exiting cleanly, do not create the MR/PR.

## Final report (keep it short)

- What was built, in 2-3 sentences
- Acceptance criteria status (done / not done, with evidence pointers)
- Findings rejected or deferred, and why
- Spec path, code report and review files
- MR/PR link

## Token discipline

- Read symbols and snippets via Codegraph/Serena before reading whole files.
- Do not restate the spec in chat, link to it.
- Do not write code into the spec. Do not create a plan file.
- Skip enrichment skills whose trigger does not apply.
- Phase 2 coding always runs in the `coder` agent or a low-cost subagent; the main session only orchestrates and checks reports.
- Small tasks: collapse Phase 1 to a 10-line spec (Goal, Acceptance criteria, Risks) and keep the same Phase 2 and 3.
