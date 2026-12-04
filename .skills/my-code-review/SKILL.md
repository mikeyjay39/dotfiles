---
name: my-code-review
description: Reviews a PR with the built-in code-review skill at a level (default medium), plus two extra reviewers and vs-policy-check. The extra checks cover runtime risks (performance, coupling, error handling, compatibility, migrations, transactions, leaks, concurrency, availability, scalability, security, validation, privacy) and code health (tests, readability, method placement, spec fidelity, dependencies, config, front-end, scope). Posts the findings as Conventional Comments with icons on the PR's Files changed tab, skips findings already posted, then runs pr-summary-for-human. Takes a PR number or URL and an optional level (low, medium, high, xhigh, max). Use when asked to review a PR and post inline comments.
---

# My Code Review

The user's original instructions:

> Create a new skill called my-code-review that extends the built in code-review agent skill. It should take a PR link or number as an argument with an optional level argument that should default to medium if not specified. It should run the built in code-review agent skill with that level and post the feedback as in line comments on the files changed section. They should be in the conventional comments format like the ones specified here: https://conventionalcomments.org/#labels . Other things to look for should be performance issues such as unoptimized algorithms, eg doing an O(n^2) lookup on a collection when an O(n) lookup via hashing is available. Other performance issues might be serialized network requests that could either be batched or sent concurrently. Other things to look for should be unnecessary coupling in code such as not using DTOs across bounded contexts for complex sub domains. Another is observability and proper logging to be added judiciously where necessary to aid live debugging. The skill should also check for race conditions, availability, scalability, and security issues. Check to make sure user input is sanitized and validated where appropriate.
>
> This skill should also call the pr-summary-for-human skill I have.

The first change:

> Add icons to the conventional comment labels to help visualize them. Also, add that if we are reviewing a PR for a code base that uses object oriented programming, then look for opportunities to attach methods as either instance methods or static methods to existing classes/structs/objects instead of having free floating functions that are hard to find.

The second change added the checks that professional reviewers use: test quality, error handling, backward compatibility, migration and deploy safety, transactions and consistency, resource leaks, time and money, null and boundary cases, readability, project rules, spec fidelity, dependencies, config and feature flags, PR scope, privacy, and front-end. It also added: skip findings already posted, skip generated files, and limit the number of inline comments.

The arguments are in `$ARGUMENTS`.

Write all prose in ASD-STE100 Simplified Technical English. This includes the PR comments. Do not apply STE to code identifiers or quoted text.

## Guardrails

- Make two writes only:
  1. One PR review with the event `COMMENT`, with `gh api .../pulls/<n>/reviews`.
  2. One general comment, from `pr-summary-for-human`.
- Do not approve or request changes. Do not commit, push or change the code.
- Do not call `code-review` with `--comment` or `--fix`. This skill posts the comments itself, in Conventional Comments format.
- Post as soon as the comments are verified. The user does not want to see a draft first.
- The PR must be open. If it is not, stop and tell the user.
- Every comment must come from code that you read and verified.
- Post at most 15 inline comments. Section 7 tells where the rest go.

## Steps

### 1. Parse the arguments

- **Target:** a PR number or a PR URL. It is necessary. If it is absent, stop and ask the user for it.
- **Level:** one of `low`, `medium`, `high`, `xhigh` or `max`, in any position. When it is absent, use `medium`.
- If the level is `ultra`, stop. The `ultra` review runs in the cloud and does not return findings to this session. Tell the user to run `/code-review ultra <PR>` directly.

### 2. Find the PR and its context

```bash
gh pr view <target> --json number,url,title,body,state,baseRefName,headRefName,headRefOid,additions,deletions,changedFiles,closingIssuesReferences
gh repo view --json nameWithOwner -q .nameWithOwner
```

For a PR URL in a different repo, add `--repo <owner>/<repo>` to each `gh` command.

- Record the PR number, the owner, the repo, the head SHA, the PR body and the linked issues. The PR body and the linked issues are the spec for step 3.
- If the branch is checked out locally and `git rev-parse HEAD` is the head SHA, read files with git. Record this as "local checkout: yes".
- If not, use `gh pr diff <n>`, and read whole files with `gh api repos/<owner>/<repo>/contents/<path>?ref=<headRefOid> -q .content | base64 -d`.

**Find the files to skip.** Do not review these files, and do not comment on them:

- Lock files: `package-lock.json`, `pnpm-lock.yaml`, `yarn.lock`, `Cargo.lock`, `go.sum`, `poetry.lock`, `Gemfile.lock`, and similar.
- Generated code: files with a `@generated`, `DO NOT EDIT` or `auto-generated` header, and paths such as `generated/`, `__generated__/`, `*.pb.go`, `*.g.ts`, `dist/` or `build/`.
- Snapshots: `__snapshots__/`, `*.snap`.
- Vendored code: `vendor/`, `third_party/`.

Lock files are still in scope for the dependency check in step 3. Read them only to see which packages changed.

**Read the comments already on the PR:**

```bash
gh api --paginate repos/<owner>/<repo>/pulls/<n>/comments -q '.[] | {path, line, body}'
gh api --paginate repos/<owner>/<repo>/pulls/<n>/reviews -q '.[] | {user: .user.login, body}'
```

Step 5 uses this list to remove duplicates.

### 3. Start the two extra reviewers

The built-in `code-review` looks mainly for correctness bugs. Two more reviewers look for the other issues.

Spawn two `general-purpose` subagents in the background, in one message, each with a clean context. Do not give them your conversation. Give each one the shared header, then its own checklist, then the shared output rules.

**Shared header.** Fill in the values:

```text
Review PR #<n> (<url>) in <owner>/<repo>. The head SHA is <headRefOid>.
Read the diff with `gh pr diff <n> --repo <owner>/<repo>`. Read the surrounding code, callers and sibling paths when you need context.
Do not review or comment on these files: <list of skipped files from step 2>.
Do not edit files. Do not commit. Do not post to GitHub.
Review level: <level>. At low, report only high-confidence issues that matter. At medium, report the issues you are confident about. At high, xhigh or max, also report lower-confidence issues, marked confidence "low".
```

**Reviewer A: runtime risks.**

```text
Look for these issues in the changed code:
1. Performance: algorithms with a bad complexity, for example an O(n^2) nested lookup where a hash map or set gives O(n). Repeated work in loops. N+1 queries. Network or database calls sent one after the other that can be batched or sent concurrently (for example Promise.all or a batch endpoint).
2. Coupling: domain models that leak across bounded contexts. No DTO or anti-corruption layer at a context boundary for a complex sub-domain. Dependencies that point the wrong way.
3. Error handling: swallowed exceptions, empty catch blocks, errors that are logged but not propagated, errors that lose their cause, and error messages that show internals to users.
4. Backward compatibility: breaking changes to public APIs, event or message schemas, GraphQL or REST responses, and config keys, when consumers deploy separately. Ask for versioning or a deprecation path.
5. Migrations and deploy safety: migrations that lock large tables, column renames or drops that break the old version during a rolling deploy, migrations with no rollback, backfills with no batching, and changes that are not safe to roll back.
6. Transactions and consistency: multi-step writes with no transaction, dual writes (for example a database write and a message publish) with no outbox, and cache entries that are not invalidated when the data changes.
7. Resource leaks: connections, file handles, streams, subscriptions, timers and listeners that are not closed or disposed.
8. Race conditions: shared mutable state, check-then-act, missing locks or idempotency, promises that are not awaited, events that can arrive out of order.
9. Availability: no timeout, retries with no limit or no backoff, a failure in one dependency that stops the caller, no fallback.
10. Scalability: memory or result sets with no limit, no pagination, work per request that grows with the data size, hot keys.
11. Security: authorization gaps, injection, secrets in code, unsafe deserialization.
12. Input validation: user input that is not validated or sanitized at a trust boundary (API, CLI, message consumer, file upload).
13. Time, money and numbers: time zone mistakes, local time where UTC is necessary, floating-point types for money, integer overflow, and rounding errors.
14. Null and boundary cases: empty collections, off-by-one errors, missing optional fields, and array indexes that are not checked.
15. Observability: no log, metric or trace context at a failure path or a decision point that live debugging needs. Be judicious. Also report log noise and logs in hot loops.
16. Privacy: personal data in logs, analytics or error trackers. Personal data with no retention or deletion path.
```

**Reviewer B: code health.** Fill in the PR body and the linked issues:

```text
Look for these issues in the changed code:
1. Test quality: tests that build their input by hand where the real production path can produce it, missing tests for edge cases and failure paths, tests that assert nothing useful, tests that mock the unit under test, and changed behavior with no test.
2. Readability: read ~/.claude/skills/clean-code/SKILL.md and use its checklist. Report unclear names, large functions, deep nesting, dead code, and comments that explain what instead of why. Match the conventions of the repo, not your own preferences.
3. Method placement: first decide if the code base is object-oriented in the changed area (classes, structs with methods, or objects that own behavior). If it is, find new free-floating functions that act on the data of one type and are hard to find. Say if each one must be an instance method (it uses the object's state) or a static method (it belongs to the type but uses no instance state), and on which class, struct or object. Do not report pure utilities with no clear owner type. Do not report this for a code base that is mainly functional.
4. Spec fidelity: compare the code with this spec. Report behavior that the spec asks for and the code does not do, and code that does more than the spec asks for.
   PR body: <PR body>
   Linked issues: <titles and bodies of the linked issues, or "none">
5. Dependencies: new packages and version bumps. Report licenses that are not permissive, packages with no recent releases, and large packages added for a small feature. Read the lock files only for this check.
6. Config and feature flags: hard-coded values that must be config, secrets in config files, and flags with no default or no removal plan.
7. Front-end, only if the diff changes UI code: accessibility gaps (labels, keyboard access, contrast), missing loading and error states, and user-visible strings that are not translated when the repo translates others.
8. PR scope: the PR is too large to review well (more than about 800 changed lines of production code), or it mixes refactoring with behavior changes. Report this with path "" and line 0.
```

**Shared output rules:**

```text
Return only a JSON array. Each item:
{"path": "<repo-relative path>", "line": <line on the new side>, "start_line": <optional first line of a range>,
 "category": "<one category from the list below>",
 "severity": "high|medium|low", "confidence": "high|low",
 "subject": "<one line>", "discussion": "<what, why it matters, the concrete failure or cost, the fix>",
 "suggestion": "<optional exact replacement code for the line or range>"}
Categories: performance, coupling, errors, compatibility, deploy, consistency, resources, concurrency, availability, scalability, security, validation, numbers, correctness, observability, privacy, tests, readability, design, spec, dependencies, config, accessibility, scope.
Use "design" for method placement and "correctness" for null and boundary cases. If you find no issues, return [].
```

### 4. Run the built-in review and the policy check

1. Invoke the Skill tool with the skill `code-review` and the args `<level> <PR number>`. If the PR is in a different repo than the current directory, pass the PR URL in place of the number. Record each finding: the path, the line, the summary and the failure scenario.
2. If "local checkout: yes", invoke the Skill tool with the skill `vs-policy-check` and the PR number. It checks the diff against `AGENTS.md`, `CLAUDE.md` and the repo policies, and reports docs that need an update. Convert each finding with a `file:line` into a finding with the category `policy`. Put findings with no line in the review body.
   If "local checkout: no", skip this step and say so in the review body under `Not verified`.

### 5. Verify, merge and order the findings

1. Wait for the two subagents from step 3.
2. Read the code at each subagent finding. Remove each finding that is not correct. The built-in review already verifies its own findings.
3. Remove each finding on a skipped file from step 2.
4. Merge duplicates. Two findings are duplicates when they have the same path, lines near each other, and the same root cause. Keep one comment, and merge the useful text.
5. Remove each finding that a comment on the PR already covers (the list from step 2). A comment covers a finding when it is on the same path, near the same line, and about the same root cause. Count these as "already posted".
6. Order the findings by severity: blocking issues first, then non-blocking issues, suggestions, questions, then nitpicks and the rest. In each group, put high confidence first.

### 6. Write each finding as a Conventional Comment

Use this shape. It is the GitHub Markdown form of `<label> [decorations]: <subject>`:

````markdown
<icon> **<label> (<decorations>):** <subject>

<discussion: what the issue is, why it matters, the concrete failure or cost>

```suggestion
<optional exact replacement for the commented line or range>
```
````

Put the icon of the label before the bold label:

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

When the comment has the `blocking` decoration, put 🚫 after the label icon. Example: `🐛🚫 **issue (blocking, security):** ...`.

Select the label and decorations:

- A correctness bug, a security hole, a race condition, a data loss, a breaking change with no migration path, or a migration that is not safe to deploy: `issue (blocking, <category>)`.
- A strict policy violation from `vs-policy-check`: `issue (blocking, policy)`. A recommended policy: `suggestion (non-blocking, policy)`.
- Swallowed errors, resource leaks, missing transactions, and money or time zone errors: `issue (blocking, <category>)` when they cause a real failure, else `issue (non-blocking, <category>)`.
- A material performance, availability, scalability or coupling issue: `issue` or `suggestion`. Use `non-blocking` unless it causes a real failure.
- Changed behavior with no test: `todo (non-blocking, tests)`. A weak test: `suggestion (non-blocking, tests)`.
- Missing logs or metrics: `suggestion (non-blocking, observability)`.
- Method placement and readability: `suggestion (non-blocking, design)` or `polish (non-blocking, readability)`.
- A spec gap: `question (non-blocking, spec)`, unless the code clearly does not meet the spec. Then use `issue (blocking, spec)`.
- Dependency and config items: `chore (non-blocking, <category>)` or `question (non-blocking, <category>)`.
- A finding with low confidence: `question (non-blocking, <category>)`.
- A small style item: `nitpick (non-blocking)`.

The category decorations are the categories from step 3, plus `policy`.

Add a ` ```suggestion ` block only when the fix is small and exact for the commented lines. Keep code identifiers and quoted code verbatim.

### 7. Anchor and post the review

1. Check that each line is in a diff hunk. Files changed accepts a comment only on a line in a hunk:

   ```bash
   gh pr diff <n> | awk '/^\+\+\+ b\//{f=substr($0,7)} /^@@/{print f": "$3}'
   ```

   A hunk `+c,d` covers the new lines `c` to `c+d-1`. When `,d` is absent, `d` is 1.

2. Select the inline comments: the first 15 findings, in the order from step 5, that are in a hunk.

3. Put all other findings in the review body:
   - Findings that are not in a hunk. Link each one to `https://github.com/<owner>/<repo>/blob/<headRefOid>/<path>#L<line>`.
   - Findings after the first 15. Link each one to its line in Files changed: `https://github.com/<owner>/<repo>/pull/<n>/files#diff-<hash>R<line>`, where `<hash>` is `printf '%s' "<path>" | sha256sum | cut -d' ' -f1`.
   - The PR scope finding and policy findings with no line.

4. Write `<scratchpad>/pr-<n>-review.json`, or `${TMPDIR:-/tmp}/pr-<n>-review.json` when the system prompt lists no scratchpad:

   ```json
   {
     "commit_id": "<headRefOid>",
     "event": "COMMENT",
     "body": "<see below>",
     "comments": [
       { "path": "<path>", "line": 42, "side": "RIGHT", "body": "<comment>" },
       { "path": "<path>", "start_line": 10, "line": 14, "start_side": "RIGHT", "side": "RIGHT", "body": "<comment>" }
     ]
   }
   ```

   The review body holds, in this order:
   - The line `Reviewed at <short headRefOid> with code-review level <level>, plus extra checks.`
   - The number of findings for each label, with icons. Example: `🐛🚫 2 · 🐛 1 · 💡 4 · ❓ 1`.
   - The PR scope finding, if there is one.
   - `### More findings`: the findings from item 3, in the same Conventional Comments shape, each with its link. A short list item for each one is enough.
   - The line `Skipped <k> findings that comments on this PR already cover.`, when `k` is more than 0.
   - The line `Skipped files: <list>`, when step 2 skipped files.
   - A `Not verified` line. Example: you did not run the tests.

5. Check the length of the body with `wc -c`. GitHub rejects a body longer than 65,536 characters. If it is longer than 65,000, shorten each item in `More findings` to one line with its link.

6. Post all comments in one call:

   ```bash
   gh api -X POST repos/<owner>/<repo>/pulls/<n>/reviews --input <file> -q .html_url
   ```

7. If the API returns HTTP 422 for a line, move that finding to the review body. Then post again.

8. If there are no findings, post a review with only a body. Say which checks ran and at which level.

### 8. Run pr-summary-for-human

Invoke the Skill tool with the skill `pr-summary-for-human` and the PR number (or the URL for a different repo). It posts its own general comment and opens it in the browser.

### 9. Report

In the reply, give:

- The review URL and the summary comment URL.
- A table of the inline comments: icon and label, decorations, `path:line`, and subject.
- The number of findings in the review body, and the number skipped as already posted.
- The two or three findings that matter most, in plain words.
- The findings that you removed in step 5 because they were not correct, and why.
- What you did not verify.
