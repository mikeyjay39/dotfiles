---
name: my-code-review
description: Reviews a GitHub PR and posts the findings as inline Conventional Comments (with label icons) on its Files changed tab, then posts a pr-summary-for-human comment. Runs the built-in code-review at a level (default medium), plus extra reviewers for runtime risks (performance, concurrency, availability, scalability, migrations, transactions, leaks, security, validation, privacy), code health (tests, readability, method placement, spec fidelity, dependencies, config, scope), and the project rules and policies that the repo's AGENTS.md defines. Skips findings already posted. Takes a PR number or URL and an optional level (low, medium, high, xhigh, max). Use this skill whenever the user asks to review a PR, do a code review of a PR, or leave or post review comments on a PR, even when they do not name the skill. Do not use it to review a local diff that has no PR.
---

# My Code Review

The built-in `code-review` looks mainly for correctness bugs, and it does not post in Conventional Comments format. This skill adds reviewers for the other issues that a senior reviewer looks for, and posts one review that a human can act on quickly.

The arguments are in `$ARGUMENTS`.

Write all prose in ASD-STE100 Simplified Technical English. This includes the PR comments. Do not apply STE to code identifiers or quoted text.

## Guardrails

- Make two writes only: one PR review with the event `COMMENT`, and one general comment from `pr-summary-for-human`.
- Do not approve or request changes. Do not commit, push or change the code of the PR.
- Do not call `code-review` with `--comment` or `--fix`. This skill posts the comments itself.
- Post as soon as the comments are verified. The user does not want to see a draft first.
- The PR must be open. If it is not, stop and tell the user.
- Every comment must come from code that you read and verified. A false comment costs the PR author more time than a missed nitpick.

## Steps

### 1. Parse the arguments

- **Target:** a PR number or a PR URL. It is necessary. If it is absent, stop and ask the user for it.
- **Level:** one of `low`, `medium`, `high`, `xhigh` or `max`, in any position. When it is absent, use `medium`.
- If the level is `ultra`, stop. The `ultra` review runs in the cloud and does not return findings to this session. Tell the user to run `/code-review ultra <PR>` directly.

Set `<tmp>` to the scratchpad directory from the system prompt, or to `${TMPDIR:-/tmp}` when there is none.

### 2. Get the PR, a worktree, and the comments already posted

```bash
gh pr view <target> --json number,url,title,body,state,baseRefName,headRefOid,additions,deletions,changedFiles,closingIssuesReferences
gh pr diff <target> > <tmp>/pr-<n>.diff
gh api --paginate repos/<owner>/<repo>/pulls/<n>/comments -q '.[] | {path, line: (.line // .original_line), body}'
gh api --paginate repos/<owner>/<repo>/pulls/<n>/reviews -q '.[] | select(.body != "") | {user: .user.login, body}'
```

For a PR in a different repo than the current directory, add `--repo <owner>/<repo>`. The PR body and the linked issues are the spec. Get the title and body of each linked issue with `gh issue view`.

**Make the code readable from disk.** Reviewers work much faster with local files than with one `gh api` call per file, and the project rules in `AGENTS.md` can apply per directory.

- If the current repo is the PR repo and `git rev-parse HEAD` is the head SHA, set `<repo_dir>` to `git rev-parse --show-toplevel`.
- Else, if the current repo is the PR repo, make a detached worktree:

  ```bash
  git fetch --quiet https://github.com/<owner>/<repo>.git pull/<n>/head
  git worktree add --detach <tmp>/pr-<n>-<short sha> <headRefOid>
  ```

  Set `<repo_dir>` to the worktree, and remove it in step 8.
- Else, set `<repo_dir>` to "none". Reviewers then read files with `gh api repos/<owner>/<repo>/contents/<path>?ref=<headRefOid> -q .content | base64 -d`.

**Find the files to skip.** Do not review or comment on:

- Lock files: `package-lock.json`, `pnpm-lock.yaml`, `yarn.lock`, `Cargo.lock`, `go.sum`, `poetry.lock`, `Gemfile.lock`, and similar. The dependency check still reads them to see which packages changed.
- Generated code: a `@generated`, `DO NOT EDIT` or `auto-generated` header, or a path such as `generated/`, `__generated__/`, `*.pb.go`, `*.g.ts`, `dist/` or `build/`.
- Snapshots (`__snapshots__/`, `*.snap`) and vendored code (`vendor/`, `third_party/`).

### 3. Start the background work in one message

Spawn these `general-purpose` subagents in the background, all in one message, each with a clean context:

1. **Summary.** Prompt: `Invoke the Skill tool with the skill pr-summary-for-human and the args <PR URL>. Return only the URL of the comment it posts.` It does not use the review findings, so it runs in parallel with the review.
2. **Reviewers.** The number depends on the level. In iteration tests, a third reviewer at `medium` cost about 35% more and found no more issues.
   - `low`: one reviewer with all three checklists. Tell it to report only high-confidence issues with severity high or medium.
   - `medium`: two reviewers. One gets checklists A and B. One gets checklist C.
   - `high`, `xhigh` and `max`: three reviewers, one for each checklist.

Give each reviewer the shared header, its checklist(s), then the shared output rules. Do not give them your conversation.

**Shared header.** Fill in the values:

```text
Review PR #<n> (<url>) in <owner>/<repo>. The head SHA is <headRefOid>.
The diff is in <tmp>/pr-<n>.diff. The code at the head SHA is in <repo_dir>. Read the surrounding code, callers and sibling paths when you need context.
Do not review or comment on these files: <skipped files>.
Do not edit files. Do not commit. Do not post to GitHub.
Review level: <level>. At low, report only high-confidence issues that matter. At medium, report the issues you are confident about. At high, xhigh or max, also report lower-confidence issues, marked confidence "low".
Report an issue only when you can name the concrete input or event that causes the failure, or the concrete cost. Report a complexity issue only when n can grow with the data; a loop over a small fixed set is not one.
```

**Checklist A: data and trust.**

```text
Look for these issues in the changed code:
1. Security: authorization gaps, injection (SQL, shell, template, path), secrets in code, unsafe deserialization.
2. Input validation: user input that is not validated or sanitized at a trust boundary (API, CLI, message consumer, file upload).
3. Privacy: personal data in logs, analytics or error trackers. Personal data with no retention or deletion path.
4. Error handling: swallowed exceptions, empty catch blocks, errors that are logged but not propagated, errors that lose their cause, and error messages that show internals to users.
5. Backward compatibility: breaking changes to public APIs, event or message schemas, responses, and config keys, when consumers deploy separately.
6. Migrations and deploy safety: migrations that lock large tables, renames or drops that break the old version during a rolling deploy, no rollback, backfills with no batching.
7. Transactions and consistency: multi-step writes with no transaction, dual writes (for example a database write and a message publish) with no outbox, caches that are not invalidated, or that are local to one instance when the service runs on many.
8. Time, money and numbers: time zone mistakes, local time where UTC is necessary, floating-point money, integer overflow, rounding errors.
```

**Checklist B: runtime.**

```text
Look for these issues in the changed code:
1. Performance: algorithms with a bad complexity, for example an O(n^2) nested lookup where a hash map or set gives O(n). Repeated work in loops. N+1 queries. Network or database calls sent one after the other that can be batched or sent concurrently. Check if the code base already has a batch API.
2. Concurrency: shared mutable state, check-then-act, missing locks or idempotency, promises that are not awaited, events that can arrive out of order.
3. Availability: no timeout, retries with no limit or no backoff, a failure in one dependency that stops the caller, no fallback.
4. Scalability: result sets or memory with no limit, no pagination, no upper limit on a page size, work per request that grows with the data size, hot keys.
5. Resource leaks: connections, file handles, streams, subscriptions, timers and listeners that are not closed on every path, including early returns and exceptions.
6. Null and boundary cases: empty collections, off-by-one errors (for example 1-based pages used as 0-based), missing optional fields, unchecked array indexes.
7. Coupling: domain models that leak across bounded contexts, no DTO or anti-corruption layer at a context boundary for a complex sub-domain, dependencies that point the wrong way.
8. Observability: no log, metric or trace context at a failure path or a decision point that live debugging needs. Be judicious. Also report log noise and logs in hot loops.
```

**Checklist C: code health and project rules.** Fill in the spec:

```text
Look for these issues in the changed code:
1. Test quality: changed behavior with no test, missing tests for edge cases and failure paths, tests that assert nothing useful, tests that mock the unit under test, tests that build input by hand where the production path can produce it.
2. Readability: read ~/.claude/skills/clean-code/SKILL.md and use its checklist. Report unclear names, large functions, deep nesting, dead code, and comments that explain what instead of why. Match the conventions of the repo, not your own preferences.
3. Method placement: first decide if the changed area is object-oriented (classes, structs with methods, or objects that own behavior). If it is, find each new free-floating function whose main input is one type and that reads that type's data. Propose to move that whole function onto the type, by its name, as an instance method (it uses the object's state) or a static method (it belongs to the type but uses no instance state). Do not only propose a small helper on the type: the goal is that a reader finds the behavior on the type. Do not report pure utilities with no clear owner type, or code in a mainly functional code base.
4. Spec fidelity: compare the code with the spec below, one statement at a time. Report each statement that the code does not do, and code that does more than the spec asks for.
   PR body: <PR body>
   Linked issues: <titles and bodies of the linked issues, or "none">
5. Dependencies: new packages and version bumps. Report licenses that are not permissive, packages with no recent releases, and large packages added for a small feature.
6. Config and feature flags: hard-coded values that must be config, secrets in config files, flags with no default or no removal plan.
7. Front-end, only if the diff changes UI code: accessibility gaps, missing loading and error states, user-visible strings that are not translated when the repo translates others.
8. PR scope: the PR is too large to review well (more than about 800 changed lines of production code), or it mixes refactoring with behavior changes. Report this with path "" and line 0.
9. Project rules: read AGENTS.md and CLAUDE.md at the repo root, and in each directory on the path to a changed file. Follow what they say about policies, conventions and review: if they point to other documents (for example a policy index), read those too. Report each change that breaks a rule, with category "policy". Say in "fix" if the rule is required (strict, must) or only recommended. A rule with no line, for example a doc that needs an update, gets path "" and line 0.
```

**Shared output rules:**

```text
Before you return, read the code again at each finding. Remove each finding that you cannot confirm.
Return only a JSON array. Each item:
{"path": "<repo-relative path>", "line": <line on the new side>, "start_line": <optional first line of a range>,
 "code": "<the changed line at path:line, verbatim>",
 "category": "<one category from the list below>",
 "severity": "high|medium|low", "confidence": "high|low",
 "subject": "<the problem in one line, not the fix>",
 "failure": "<the concrete input or event, and the wrong result or cost>",
 "fix": "<the change to make>",
 "suggestion": "<optional exact replacement code for the line or range>"}
Categories: security, validation, privacy, errors, compatibility, deploy, consistency, numbers, performance, concurrency, availability, scalability, resources, correctness, coupling, observability, tests, readability, design, spec, dependencies, config, accessibility, scope, policy.
Use "design" for method placement and "correctness" for null and boundary cases. If you find no issues, return [].
```

### 4. Run the built-in review

While the subagents run, invoke the Skill tool with the skill `code-review` and the args `<level> <PR number>`, or `<level> <PR URL>` for a different repo. Record each finding: the path, the line, the summary and the failure scenario.

### 5. Verify, merge and order the findings

1. Wait for the reviewer subagents. Do not wait for the summary subagent here.
2. For each reviewer finding, check that its `code` is at `path:line`, and that the failure is real. Read more code only when the claim depends on code outside the hunk. Remove each finding that is not correct, and record why. The built-in review already verifies its own findings.
3. Remove each finding on a skipped file.
4. Merge duplicates: same path, lines near each other, and the same root cause. Keep the clearest text.
5. Remove each finding that a comment on the PR already covers: same path, near the same line, and the same root cause. Count these as "already posted".
6. Order the findings: blocking issues, then non-blocking issues, suggestions, questions, then nitpicks and the rest. In each group, put high confidence first.

### 6. Write each finding as a Conventional Comment

Shape, the GitHub Markdown form of `<label> [decorations]: <subject>`:

````markdown
<icon> **<label> (<decorations>):** <subject>

<failure: the concrete input or event, and the wrong result or cost.> <Why it matters, in one sentence, if it is not obvious.> <fix: the change to make.>

```suggestion
<optional exact replacement for the commented lines>
```
````

Keep the discussion to 2–4 sentences. The PR author must see the failure and the fix without a second read. Use words of doubt only in a `question`.

| Label        | Icon | Use it for                                    |
| ------------ | ---- | --------------------------------------------- |
| `praise`     | 👏   | A clear good decision. One or two at most.    |
| `nitpick`    | 🔍   | A small preference. Always `non-blocking`.    |
| `suggestion` | 💡   | A proposed improvement.                       |
| `issue`      | 🐛   | A specific problem.                           |
| `todo`       | ✅   | A small, necessary change.                    |
| `question`   | ❓   | A possible issue that you are not sure about. |
| `thought`    | 💭   | An idea that comes from the review.           |
| `chore`      | 🧹   | A simple task before the PR can merge.        |
| `note`       | 📝   | Information for the reader. No action.        |
| `typo`       | ✏️   | A spelling error.                             |
| `polish`     | ✨   | Better quality, with nothing wrong now.       |
| `quibble`    | 🤏   | A very small preference.                      |

With the `blocking` decoration, put 🚫 after the label icon.

Example:

````markdown
🐛🚫 **issue (blocking, resources):** The connection is not released when the customer does not exist

When `existing.rowCount === 0`, the function returns before `client.release()`. Each such request keeps one of the 20 pool connections, so the API stops after 20 unknown IDs. Release the client in a `finally` block.

```suggestion
  const client = await pool.connect();
  try {
```
````

Select the label and decorations:

- A correctness bug, a security hole, a race condition, data loss, a breaking change with no migration path, or a migration that is not safe to deploy: `issue (blocking, <category>)`.
- A change that breaks a required project rule: `issue (blocking, policy)`. A recommended rule: `suggestion (non-blocking, policy)`.
- Swallowed errors, resource leaks, missing transactions, and money or time zone errors: `issue (blocking, <category>)` when they cause a real failure, else `issue (non-blocking, <category>)`.
- A material performance, availability, scalability or coupling issue: `issue` or `suggestion`. Use `non-blocking` unless it causes a real failure.
- Changed behavior with no test: `todo (non-blocking, tests)`. A weak test: `suggestion (non-blocking, tests)`.
- Missing logs or metrics: `suggestion (non-blocking, observability)`.
- Method placement and readability: `suggestion (non-blocking, design)` or `polish (non-blocking, readability)`.
- A spec gap: `question (non-blocking, spec)`, unless the code clearly does not meet the spec. Then use `issue (blocking, spec)`.
- Dependency and config items: `chore (non-blocking, <category>)` or `question (non-blocking, <category>)`.
- A finding with low confidence: `question (non-blocking, <category>)`.
- A small style item: `nitpick (non-blocking)`.

Add a ` ```suggestion ` block only when the fix is small, exact, and replaces only the commented lines. A suggestion that does not compile is worse than none.

### 7. Build and post the review

1. Write the ordered findings to `<tmp>/pr-<n>-findings.json`. Each item: `path`, `line`, optional `start_line`, `label`, `blocking` (true or false), `comment` (the full comment from step 6), and `summary` (the first line of the comment). Use path `""` for a finding about the whole PR, or a policy finding with no line.
2. Build the payload. The script puts the first 15 findings that are in a diff hunk inline, and the rest in the review body with links:

   ```bash
   python3 ~/.claude/skills/my-code-review/scripts/build_review.py \
     --diff <tmp>/pr-<n>.diff --findings <tmp>/pr-<n>-findings.json \
     --repo <owner>/<repo> --pr <n> --sha <headRefOid> --level <level> \
     --already-posted <k> --skipped-files "<list>" \
     --checks "<code-review level, the reviewer checklists that ran>" \
     --not-verified "<what you did not verify>" \
     --out <tmp>/pr-<n>-review.json
   ```

3. Post it:

   ```bash
   gh api -X POST repos/<owner>/<repo>/pulls/<n>/reviews --input <tmp>/pr-<n>-review.json -q .html_url
   ```

4. If the API returns HTTP 422, find the comment that GitHub rejects, set its `line` to 0 in the findings file so that it goes in the body, and run steps 2 and 3 again.

### 8. Finish

1. Wait for the summary subagent. Record the comment URL.
2. If step 2 made a worktree, remove it: `git worktree remove --force <tmp>/pr-<n>-<short sha>`.

### 9. Report

In the reply, give:

- The review URL and the summary comment URL.
- A table of the inline comments: icon and label, decorations, `path:line`, and subject.
- The number of findings in the review body, and the number skipped as already posted.
- The two or three findings that matter most, in plain words.
- The findings that you removed in step 5 because they were not correct, and why.
- What you did not verify.
