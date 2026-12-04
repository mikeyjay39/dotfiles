#!/usr/bin/env python3
"""Build the GitHub review payload for my-code-review.

Reads the PR diff and the ordered, rendered findings. Puts the first N findings
whose lines are in a diff hunk inline, and the rest in the review body with links.
Writes the JSON payload for `gh api .../pulls/<n>/reviews --input`.

Each finding in the findings file:
  {"path": "src/a.ts", "line": 42, "start_line": 40,      # start_line is optional
   "label": "issue", "blocking": true,
   "comment": "<the full Conventional Comment markdown>",
   "summary": "<the same comment in one line, for the review body>"}
A finding with path "" is about the whole PR (for example PR scope). It always goes in the body.
"""
import argparse
import hashlib
import json
import re
import sys

ICONS = {
    "praise": "👏", "nitpick": "🔍", "suggestion": "💡", "issue": "🐛", "todo": "✅",
    "question": "❓", "thought": "💭", "chore": "🧹", "note": "📝", "typo": "✏️",
    "polish": "✨", "quibble": "🤏",
}
BLOCKING_ICON = "🚫"
GITHUB_BODY_LIMIT = 65_000


def parse_hunks(diff_text):
    """Return {path: [(first_line, last_line), ...]} for the new side of each hunk."""
    hunks = {}
    path = None
    for line in diff_text.splitlines():
        if line.startswith("+++ "):
            target = line[4:].strip()
            path = None if target == "/dev/null" else target.removeprefix("b/")
            continue
        match = re.match(r"^@@ -\S+ \+(\d+)(?:,(\d+))? @@", line)
        if match and path:
            start = int(match.group(1))
            count = int(match.group(2)) if match.group(2) is not None else 1
            if count > 0:
                hunks.setdefault(path, []).append((start, start + count - 1))
    return hunks


def is_anchored(finding, hunks):
    """GitHub accepts a comment only when all its lines are in one hunk."""
    path = finding.get("path")
    if not path or not finding.get("line"):
        return False
    first = finding.get("start_line") or finding["line"]
    return any(lo <= first and finding["line"] <= hi for lo, hi in hunks.get(path, []))


def files_changed_link(repo, pr, path, line):
    digest = hashlib.sha256(path.encode()).hexdigest()
    return f"https://github.com/{repo}/pull/{pr}/files#diff-{digest}R{line}"


def blob_link(repo, sha, path, line):
    return f"https://github.com/{repo}/blob/{sha}/{path}#L{line}"


def label_key(finding):
    return ICONS.get(finding["label"], "") + (BLOCKING_ICON if finding.get("blocking") else "")


def count_line(findings):
    counts = {}
    for finding in findings:
        key = label_key(finding)
        counts[key] = counts.get(key, 0) + 1
    return " · ".join(f"{key} {n}" for key, n in counts.items())


def body_item(finding, link, short):
    text = finding["summary"] if short else finding["comment"]
    if not link:
        return f"- {text}"
    if short:
        return f"- {text} ([{finding['path']}:{finding['line']}]({link}))"
    indented = text.replace("\n", "\n  ")
    return f"- [{finding['path']}:{finding['line']}]({link})\n\n  {indented}"


def build_body(args, findings, body_findings, short):
    parts = [
        f"Reviewed at {args.sha[:7]} with code-review level {args.level}, plus extra checks.",
        count_line(findings) if findings else "No findings.",
    ]
    if body_findings:
        parts.append("### More findings")
        parts.extend(body_item(f, link, short) for f, link in body_findings)
    if args.already_posted:
        parts.append(f"Skipped {args.already_posted} findings that comments on this PR already cover.")
    if args.skipped_files:
        parts.append(f"Skipped files: {args.skipped_files}")
    if args.checks:
        parts.append(f"Checks that ran: {args.checks}")
    parts.append(f"Not verified: {args.not_verified}")
    return "\n\n".join(parts)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--diff", required=True, help="file with the output of gh pr diff")
    parser.add_argument("--findings", required=True, help="JSON file with the ordered findings")
    parser.add_argument("--repo", required=True, help="owner/repo")
    parser.add_argument("--pr", required=True, type=int)
    parser.add_argument("--sha", required=True, help="head SHA of the PR")
    parser.add_argument("--level", required=True)
    parser.add_argument("--max-inline", type=int, default=15)
    parser.add_argument("--already-posted", type=int, default=0)
    parser.add_argument("--skipped-files", default="")
    parser.add_argument("--checks", default="", help="the checks that ran, for the body")
    parser.add_argument("--not-verified", default="the tests were not run.")
    parser.add_argument("--out", required=True)
    args = parser.parse_args()

    hunks = parse_hunks(open(args.diff, encoding="utf-8").read())
    findings = json.load(open(args.findings, encoding="utf-8"))

    inline, body_findings = [], []
    for finding in findings:
        if finding["label"] not in ICONS:
            sys.exit(f"unknown label {finding['label']!r} in finding at {finding.get('path')}:{finding.get('line')}")
        if is_anchored(finding, hunks) and len(inline) < args.max_inline:
            inline.append(finding)
        elif not finding.get("path"):
            body_findings.append((finding, None))
        elif is_anchored(finding, hunks):
            body_findings.append((finding, files_changed_link(args.repo, args.pr, finding["path"], finding["line"])))
        else:
            body_findings.append((finding, blob_link(args.repo, args.sha, finding["path"], finding["line"])))

    body = build_body(args, findings, body_findings, short=False)
    if len(body) > GITHUB_BODY_LIMIT:
        body = build_body(args, findings, body_findings, short=True)

    comments = []
    for finding in inline:
        comment = {"path": finding["path"], "line": finding["line"], "side": "RIGHT", "body": finding["comment"]}
        if finding.get("start_line") and finding["start_line"] != finding["line"]:
            comment.update(start_line=finding["start_line"], start_side="RIGHT")
        comments.append(comment)

    payload = {"commit_id": args.sha, "event": "COMMENT", "body": body, "comments": comments}
    with open(args.out, "w", encoding="utf-8") as out:
        json.dump(payload, out, ensure_ascii=False, indent=2)
    print(json.dumps({"inline": len(comments), "in_body": len(body_findings), "body_chars": len(body), "out": args.out}))


if __name__ == "__main__":
    main()
