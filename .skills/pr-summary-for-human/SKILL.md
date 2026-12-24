---
name: pr-summary-for-human
description: Posts a review summary of a PR as a general comment, and opens the comment in the browser. The summary has before and after Mermaid UML diagrams of each use case's execution path, with a short reason for each after change, the critical code to review, the happy-path tests that prove each acceptance criterion, the trade-offs of the major decisions in non-functional terms, and the risks and gaps. Each review item, each proof test, and each after sequence or activity diagram links to its lines in the PR's Files changed tab. It does not approve or request changes. Use when asked to summarize a PR for review, or to diagram the before and after of a PR.
---

# PR Summary For Human

The user's original instructions:

> Build me an html page and launch it in the browser showing me mermaid uml diagrams of the before and after changes of the execution path of the use cases covered in this branch. Also highlight the critical areas of code that I should focus on when I do my review. Summarize the trade offs of the major decisions made in this branch in terms of non-functional requirements. Summarize any potential risks or gaps this PR might introduce.

And the later change:

> Instead of making an html page let's just post the summary as a general comment on the PR without approving or blocking. Add links to the items under critical areas to review that jump to referenced area of code in the files changed section. Similarly for the UML diagrams, if they are activity or sequence diagrams then please add a link to line under files changes where I can find the new behavior.

And the next change:

> Add a brief 1-2 sentence explanation for each "after" uml diagram explaining why the new behavior change was made and why it is necessary.

And the next change:

> Extend the skill to also include direct links to the files changed section for the most important happy path unit or integration tests that prove the branch's changes work. Ideally, it should be 1 per acceptance criteria case. If there are more than 5 then cap it at the 5 most important and make a note of this in the report. If there are none, either no AC or no corresponding tests, then make a note of this in the report.

The target is in `$ARGUMENTS`: a PR number, a PR URL, a branch name, or nothing. Nothing means the PR of the current branch.

Write all prose in ASD-STE100 Simplified Technical English. Do not apply STE to code identifiers or quoted text.

## Guardrails

- Make one write only: a single general comment, with `gh pr comment`. Do not approve, request changes, add line comments, commit, push or change the code.
- Post as soon as the comment is written and every diagram renders (step 6). The user does not want to see a draft first.
- The target must have an open PR. If it has none, stop and tell the user.
- Every claim must come from code you read. Give a link for each review item, each risk, each proof test, and each after sequence or activity diagram.
- Say in the comment what you did not verify (for example, you did not run the tests).

## Steps

### 1. Find the change

```bash
gh pr view <target> --json number,url,title,body,state,baseRefName,headRefName,baseRefOid,headRefOid
gh repo view --json nameWithOwner -q .nameWithOwner
```

- If the branch is checked out locally, read the diff and the files with git. Git lets you read whole files.

  ```bash
  git merge-base <headRefOid> origin/<baseRefName>
  git log --oneline origin/<baseRefName>..<headRefOid>
  git diff --stat origin/<baseRefName>...<headRefOid>
  git diff origin/<baseRefName>...<headRefOid> -- . ':(exclude)*.spec.*' ':(exclude)*.test.*'
  ```

- If it is not checked out, use `gh pr diff <n>`, and read whole files with `gh api repos/<owner>/<repo>/contents/<path>?ref=<headRefOid> -q .content | base64 -d`.
- Read the commit messages and the PR body. They state the intent. You compare the code against it in step 3.
- Find the acceptance criteria (AC). Look in these sources, in this order:
  1. The PR body: an "Acceptance criteria" section, a checklist, or Gherkin scenarios.
  2. A linked GitHub issue: `gh issue view <n> --json title,body`.
  3. A linked Notion ticket (`TKT-…`): read it with the `vs-notion` skill.

  Give each AC a short name. If no source has AC, record "no AC".
- Read the nearest `AGENTS.md` or `README.md` of the changed area for the domain words.

### 2. Read the code around the diff

A diff alone hides the execution path. For each changed production file:

- Read the whole changed function and its callers. Trace the path from the entry point (consumer, controller, resolver, CLI) to the store or output.
- Read the sibling paths that the diff did **not** change but that share the new concept. Example: the diff changes the Create handler, so read the Modify and Cancel handlers too. Gaps are often in the paths nobody touched.
- `grep` each new field, method and type. Find every producer and every consumer. A field that is read but never written in production is a gap.
- List the new test names: `git diff <base>...<head> -- '*.spec.*' '*.test.*' | grep -E '^\+\s*(it|test|describe)\('`. For each important test, check that it runs the production path. A test that builds its input by hand can pass when the real handler never produces that input.
- For each AC, find the happy-path unit or integration test that runs the production path for it. Prefer a test that the PR adds or changes. A test that builds its input by hand, or that checks only an error path, is not proof. Record each AC that has no such test.

### 3. Decide the content

- **Use cases:** 2 to 5 flows that the PR changes, named for a reader (for example, "Trade Create sent again"). Include an unchanged flow when it shows a gap.
- **Diagrams:** for each use case, a **before** and an **after** diagram of the same type. Use:
  - `sequenceDiagram` for the end-to-end path across components.
  - `flowchart` (activity) for a decision function (guards, branches, outcomes).
  - `classDiagram` for a change to the domain model or state shape.
  - Highlight new or risky parts. The syntax is different for each diagram type:
    - `flowchart`: `style <id> stroke:<color>,stroke-width:2px`.
    - `sequenceDiagram`: put the new messages in a `rect rgba(<r>, <g>, <b>, 0.15)` … `end` block. A sequence diagram has no `style` statement, and a `style` line breaks the whole diagram.
  - Do not put a `;` in a sequence-diagram message or note. Mermaid reads it as the end of the line. Write "then" or "," in its place.
  - In a `flowchart`, put 1 word on each label line. GitHub cuts off the text in flowchart boxes, even short lines. Use `<br/>` in place of each space: `A["Add<br/>lib<br/>to<br/>package.json"]`.
    - An identifier, or a call such as `load(ownsRoot)`, is 1 word.
    - Write edge text as `-->|"text"|`, also with 1 word on each line.
  - In other diagram types, keep each line of a label to 24 characters or fewer. GitHub cuts off longer lines, and the render check in step 6 does not show it. Split a longer label with `<br/>`. This rule applies to:
    - participant names: `participant G as injected-lib-paths<br/>generator`
    - sequence messages and notes: `P->>R: map exports<br/>to entry points`
    - `loop`, `alt`, `else` and `opt` labels
  - Split a long identifier at a word boundary, for example `injectedLib<br/>EntryPoints`.
  - Give each participant a short alias, and put the long name after `as`.
- **New-behavior locations:** for each **after** `sequenceDiagram` and `flowchart`, record the `path:line` (or line range) on the new side where the new behavior is. Use one location per new step or branch that matters, usually 1 to 3.
- **Why the change:** for each **after** diagram of every type, write 1 or 2 sentences. Say why the PR makes the new behavior, and why it is necessary. Name the problem, bug or requirement that the before behavior does not meet.
  - Take the reason from the PR body, the commit messages, the linked ticket or issue, or the code and tests.
  - If no source states the reason, write the most likely reason and mark it "(inferred)". Then add a question for the author.
- **Outcome table:** when the change alters results, show each input case with its before and after result.
- **Review focus:** 4 to 8 places, in priority order, each with `path:line` or a line range, what to check, and why. Mark the 2 or 3 highest-risk places.
- **Proof tests:** one happy-path unit or integration test for each AC, with `path:line` of its `it(` or `test(` line.
  - More than 5 AC: keep the 5 most important. Put the AC of the main use case first, then the AC with the highest risk. Record the total number of AC for the cap note.
  - An AC with no matching test: keep it in the list with "No matching test". Add a test-coverage row to Risks and gaps.
  - No AC: list no tests. Record the none note "the PR has no acceptance criteria".
  - AC, but no AC has a matching test: list no tests. Record the none note "no test in the PR proves the acceptance criteria".
  - Do not make up AC from the code.
- **Trade-offs:** one row per major decision. For each decision, name the non-functional requirement that it optimizes and the one that it sacrifices. Use the list: correctness, consistency, performance, scalability, availability, storage, compatibility, rollback, operability, maintainability, security. Add a short qualifier when one word is not clear (for example, "Performance (load on Redis)" against "Performance (CPU)").
  - A decision always has a cost. If you can not find the requirement that it sacrifices, read the code again. Do not leave the cell empty.
  - The two requirements can have the same name with different qualifiers. Example: "Correctness (step membership)" is optimized, and "Correctness (delivered rate)" is sacrificed.
- **Risks and gaps:** one row per item with severity (High, Medium, Low), what it is, where it is and why. Include migration, deploy, rollback, data-change and test-coverage risks. Include mismatches between the commit or PR text and the code.
- **Questions for the author:** the open points you can not settle from the code.

### 4. Build the links

Each `path` is relative to the repo root.

- **Files changed link:** `https://github.com/<owner>/<repo>/pull/<n>/files#diff-<hash>R<line>`, where `<hash>` is the SHA-256 of the path:

  ```bash
  printf '%s' "<path>" | sha256sum | cut -d' ' -f1
  ```

  For a range, end with `R<start>-R<end>`. `R` is the new side of the diff. Use `L<line>` only for a line that the PR deleted.

- **Check the line is in the diff.** Files changed can only scroll to a line inside a hunk. Read the hunk headers:

  ```bash
  git diff <base>...<headRefOid> -- "<path>" | grep -E '^@@'
  ```

  A header `@@ -a,b +c,d @@` covers new lines `c` to `c+d-1`. When `,d` is absent, `d` is 1.

- **Line not in the diff:** link to the file at the reviewed commit, and write "(not in the diff)" after the link:

  `https://github.com/<owner>/<repo>/blob/<headRefOid>/<path>#L<line>` (for a range, `#L<start>-L<end>`).

- **Proof tests:** use the same rules. Link to the `it(` or `test(` line. A test that the PR did not change gets the blob link and "(not in the diff)".

- **Link text:** `path:line`. When the path is long, drop the leading folders up to the project folder (for example, `src/domain/position/position.ts:149`).

### 5. Write the comment

Write the comment to `<scratchpad>/pr-<n>-summary.md`, or to `${TMPDIR:-/tmp}/pr-<n>-summary.md` when the system prompt lists no scratchpad. Follow these rules:

- Start with `## Review summary for <ticket or PR title>`, then the line `Reviewed at <short headRefOid> · <files> files, +<added> / −<removed>`. Do not say whether you approve, and do not say whether the findings block the PR.
- Next, write a short list of what the PR does.
- Put each diagram in a ` ```mermaid ` fence. GitHub renders Mermaid.
- Put each diagram in its own `<details open><summary><strong>Before</strong></summary>` … `</details>` block. Put an empty line after `<summary>` and before `</details>`. GitHub does not support side-by-side columns.
- In each **after** block of every diagram type, below the fence and before `</details>`, add the reason first:

  `**Why:** <1 or 2 sentences>`

- In each **after** `sequenceDiagram` or `flowchart` block, below the `**Why:**` line, add one line per location:

  `**New behavior:** [path:line](link): <what the code does there>`

- Write each review-focus item as a numbered item whose heading is the link, then a line with what to check and why:

  ```markdown
  1. 🔴 **[path:line](link): `symbolName`**
     What to check, and why.
  ```

- After the review focus and before the trade-offs, add the section `### Tests that prove the change`. Write each proof test as a numbered item:

  ```markdown
  1. **AC: <short AC name>**
     [path:line](link): `it('test name')`. What the test proves, in one sentence.
  ```

  - For an AC with no matching test, write `No matching test.` in place of the link line.
  - When you applied the cap, add this line below the list: `_The PR has <N> acceptance criteria. This list shows the 5 most important._`
  - When you have no proof tests, write this line in place of the list: `_No proof tests: <none note>._`

- Start the trade-offs section with the line "Each row names the non-functional requirement that the decision optimizes (⬆️) and the one that it sacrifices (⬇️)." Then use these columns, in this order:

  `| Decision | ⬆️ Optimizes | Gain | ⬇️ Sacrifices | Cost |`

- In the risks table, make each `path:line` in the "Where / why" cell a link.
- Make each table a Markdown pipe table. Escape a literal `|` in a cell as `\|`.
- Show severity with emoji: 🔴 High, 🟠 Medium, ⚪ Low. Mark the highest-risk review items with 🔴.
- Do not add a contents list with anchor links. Heading anchors in comments are not stable.
- End with a `### Not verified` list.
- Check the length with `wc -c`. GitHub rejects a comment longer than 65,536 characters. If it is longer than 65,000, ask the user which sections to remove.

### 6. Check that each diagram renders

GitHub shows a parse error in place of a diagram that Mermaid can not read. GitHub also cuts off a long label line. Check each diagram before you post. Do not post until all of them render and the length check prints nothing.

1. Put each ` ```mermaid ` block in its own file:

   ````bash
   mkdir -p <scratchpad>/mmd && rm -f <scratchpad>/mmd/*
   awk -v d=<scratchpad>/mmd '/^```mermaid/{n++; f=sprintf("%s/d%02d.mmd",d,n); inb=1; next} /^```/{if(inb){inb=0; close(f)}; next} inb{print > f}' <file>
   ````

2. Check each label line. The check prints each line longer than 24 characters, and each flowchart line with more than 1 word, with its file and line number. No output means all labels are OK:

   ```bash
   for f in <scratchpad>/mmd/d*.mmd; do
     awk -v f="$f" -v max=24 '
       function check(label,  n, parts, i) {
         n = split(label, parts, /<br\/?>/)
         for (i = 1; i <= n; i++) {
           if (length(parts[i]) > max) printf "%s:%d: %d chars: %s\n", f, NR, length(parts[i]), parts[i]
           if (flowchart && parts[i] ~ /[^[:space:]][[:space:]]+[^[:space:]]/) printf "%s:%d: more than 1 word: %s\n", f, NR, parts[i]
         }
       }
       NR == 1 { flowchart = ($0 ~ /^[[:space:]]*(flowchart|graph)/); next }
       /^[[:space:]]*(style|classDef|linkStyle|rect|end|%%)/ { next }
       flowchart && /\|[^|]*\|/ { s = $0; while (match(s, /\|[^|]*\|/)) { t = substr(s, RSTART + 1, RLENGTH - 2); gsub(/"/, "", t); check(t); s = substr(s, RSTART + RLENGTH) }; gsub(/\|[^|]*\|/, "") }
       /"/ { s = $0; while (match(s, /"[^"]*"/)) { check(substr(s, RSTART + 1, RLENGTH - 2)); s = substr(s, RSTART + RLENGTH) }; next }
       /^[[:space:]]*(loop|alt|else|opt|par|critical) / { t = $0; sub(/^[[:space:]]*[a-z]+ /, "", t); check(t); next }
       / as / { t = $0; sub(/.* as /, "", t); check(t); next }
       /: / { t = $0; sub(/^[^:]*: /, "", t); check(t) }
     ' "$f"
   done
   ```

   For each line that it prints, split the label in `<file>` with `<br/>`. Then do steps 1 and 2 again.

3. Find a local Chrome for mermaid-cli. Its own pinned Chrome is often not installed:

   ```bash
   find ~/.cache/puppeteer -type f \( -name chrome-headless-shell -o -name chrome \) | sort | tail -1
   ```

   Write `<scratchpad>/puppeteer.json` with that path: `{"executablePath":"<path>","args":["--no-sandbox"]}`. If no Chrome is found, run `pnpm dlx puppeteer browsers install chrome-headless-shell`.

4. Render each file. A parse error gives a non-zero exit code and the failed line:

   ```bash
   for f in <scratchpad>/mmd/d*.mmd; do
     pnpm dlx @mermaid-js/mermaid-cli@11.4.2 -q -p <scratchpad>/puppeteer.json -i "$f" -o "${f%.mmd}.svg" 2>&1 | grep -A3 'Error:' && echo "$f FAIL" || echo "$f OK"
   done
   ```

   If every file fails with `corepack not found`, the fault is in pnpm, not in the diagrams. Use `npx -y` in place of `pnpm dlx`, and render again.

5. For each failed diagram, fix the block in `<file>`. Then do steps 1, 2 and 4 again, until every diagram is OK. Common causes:
   - A `style` line in a `sequenceDiagram`. Use a `rect` block.
   - A `;` in a sequence message. It ends the line.
   - A `"`, `(`, `{` or `[` in a flowchart node label with no quotes. Put the label in quotes: `A["label (x)"]`.
   - A `classDiagram` member with `<` or `>`. Use `~T~` for a generic type.

If a posted comment has a broken diagram or a cut-off label, fix the file, do steps 1 to 5, and then edit the comment in place. Do not post a second comment:

```bash
gh api -X PATCH repos/<owner>/<repo>/issues/comments/<comment id> -F body=@<file> -q .html_url
```

### 7. Post and open

```bash
gh pr comment <n> --body-file <file>    # prints the comment URL
```

Open the comment URL with the first command that exists:

```bash
command -v explorer.exe && explorer.exe "<url>"   # WSL
command -v open && open "<url>"                   # macOS
command -v xdg-open && xdg-open "<url>"           # Linux
```

`explorer.exe` returns exit code 1 when it succeeds. Do not treat that as a failure.

### 8. Report

In the reply, give:

- The comment URL.
- What the comment holds, in a short list.
- The two or three findings that matter most, in plain words.
- The number of proof tests. Give the cap note or the none note when one applies.
- What you did not verify.
