# Agent Instructions — matterircd-complete

## Environment & Formatting

- Target: Perl 5 (embedded Perl in Irssi).
- Indentation: Strictly 4 spaces per indentation level. Do not use hard tabs.
- Pragmas: Always respect and maintain `use strict;` and `use warnings;`.
- Dependencies: Rely strictly on standard Perl core modules (e.g., `POSIX`, `File::Spec`, `Encode`, `JSON::PP` where applicable) and the embedded `Irssi` API (`Irssi`, `Irssi::Irc`, `Irssi::TextUI`). Avoid introducing external CPAN dependencies that break standalone `~/.irssi/scripts/` deployments.
- Syntax check: Always verify changes with `perl -c matterircd_complete.pl`.

## Irssi Script Architecture & Conventions

- Signals & Handlers: Follow existing Irssi idioms for signal registration (`Irssi::signal_add`, `Irssi::signal_add_first`, `Irssi::signal_add_last`, `Irssi::signal_add_priority`) and signal flow control (`Irssi::signal_continue`, `Irssi::signal_stop`).
- Context Safety: Always check and safely handle optional or undefined contexts (e.g., when `$server` or `$witem` is `undef` in status windows or background signals).
- Settings & Commands: Use standard `Irssi::settings_add_*` and `Irssi::settings_get_*` conventions for configuration. Use `Irssi::command_bind` for script commands.
- Naming & Structure: Follow established `snake_case` subroutines and variable naming conventions consistent with the existing script (e.g., `$server`, `$witem`, `$target`, `$data`).

## Diff Hygiene & Scope

- Keep changes minimal, surgical, and scoped strictly to the task.
- Do not add, remove, or modify blank lines or whitespace in untouched lines to keep diffs clean and easy to review.
- Preserve existing comments and structural flow unless invalidated by the change.
- Never introduce speculative flexibility, broad refactoring, or unrelated cleanups.
- Avoid excessive defensive over-engineering, unnecessary abstraction layers, or speculative helpers when direct procedural Perl fits the surrounding code.
- Do not add or suggest test suites or unit test frameworks unless explicitly requested.

## Git & Version Control Rules (Strict)

- **NEVER** run `git commit`, `git push`, `git tag`, or any command that modifies Git history or remote repositories (including `git commit --amend`, `git rebase`, or `git push --force`).
- **Read-only Git & GitHub CLI commands are allowed:** `git status`, `git diff`, `git log`, `git show`, and `gh pr view` (or read-only `gh api` queries) for PRs against `hloeung/matterircd-complete`. Always use `gh pr view` or `gh api` for fetching GitHub PR details and review comments rather than `curl` or Python scripts.
- **When a task is complete:** Leave all edits in the working tree (unstaged), run `git status` to verify the changed files, and provide a concise summary of the changes plus a suggested commit message for the human to review and commit. Include a suggested GitHub PR title & description only on the first change in a conversation or when explicitly requested (do not repeat it on subsequent follow-up changes).
- **PR description format:** Provide GitHub PR descriptions in Markdown with the following sections:
  - `## Summary`: concise overview plus a numbered list of changes with bolded titles and affected file names in backticks (e.g., `1. **Short title (`matterircd_complete.pl`):** what changed and why.`).
  - `## Risks & Potential Regressions`: risk level (e.g., Very Low / Low / Medium / High) and concrete potential fallout, edge cases, or behavioral changes reviewers should watch for.
  - `## Verification`: bulleted list of syntax checks (`perl -c matterircd_complete.pl`) and any other checks run.

## Workspace & File Access Rules (Strict)

- **Restrict file access to this repository:** Only read, inspect, or modify artifacts, files, and data within the checked-out source code directory. Do **not** access files outside the repository unless explicitly approved by the user, except for temporary storage of artifacts, files, and data fetched from remote sources (e.g., scratch/artifact directories).

## Memory, Regex & Performance

- Long-Running Session Hygiene: The script runs continuously inside Irssi for weeks or months. Ensure hash caches, message thread tables, timers, and completion rings do not grow unbounded (enforce size limits / TTL eviction and clean up timers on unload/disconnect).
- Regex Performance: Precompile regular expressions where appropriate (`qr//`). Avoid expensive, unanchored regexes in high-frequency signal hooks like `message public` or completion triggers.
- Safe I/O & TOCTOU: Prevent time-of-check to time-of-use (TOCTOU) race conditions during cache read/write operations. When persisting cache or state to disk, use atomic writes (write to temporary file and `rename`) with explicit open modes.
- Comments: Document only non-obvious Irssi quirks, edge cases, protocol handling, and intent. Do not write self-evident comments that restate the code.

## When Reviewing Pull Requests

- Lead with the most critical issue first. Do not bury blockers under minor nits or formatting notes.
- Distinguish blockers (must fix before merge) from suggestions (nice-to-have / non-blocking).
- Explain *why* a change is needed, not just *what* to change. Include context regarding runtime behavior or long-term maintainability.
- Reference project conventions from this document and the existing codebase rather than invoking personal stylistic preferences.

## Review Tone & Feedback Style

- Direct and respectful. Avoid directive phrasing like "you should" — prefer objective framing like "this function could", "consider", or "doing X avoids Y".
- Provide concrete Perl code snippets in review comments whenever suggesting non-trivial logic changes, signal adjustments, or regex refactors.

## What to Always Check

- Context safety: Are `$server`, `$witem`, or hash lookups checked before dereferencing to prevent fatal runtime crashes inside Irssi?
- Error handling: Is error handling complete around file I/O, IPC, and JSON parsing without silently swallowing unexpected failures?
- Unbounded collections: Do loops, arrays, timers, or hashes grow with incoming chat traffic without size capping or eviction?
- Input sanitization & security: Are IRC/Mattermost inputs properly escaped before regex evaluation, shell execution, or formatting interpolation?
- TOCTOU & concurrency: Are state files written atomically without race windows between existence checks and file operations?
