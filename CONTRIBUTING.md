# Contributing

Work on this app starts from an issue and reaches `main` through a small pull
request that someone else reviews. The rules for the code itself are in
[AGENTS.md](AGENTS.md); they apply to people and agents alike.

## Start from an issue

- Every change has an issue, except typos and other one-line fixes. Use the
  bug, feature or Sure contract template.
- A product decision (what the app does, what it charges for, what it writes
  to Sure) is made in the issue, before the code. Once it is decided, the
  pull request records it in `AGENTS.md` or the area's document.
- Large work is an issue with a checklist of smaller issues. Each smaller
  issue is its own pull request.
- Say on the issue when you start, so two people do not build the same thing.

## Branches

- Branch from the latest `main`. Name the branch for its kind and the issue:
  `feat/88-merchant-logos`, `fix/90-forward-auth`, `docs/…`, `chore/…`.
- One branch, one change. Do not keep a long-lived branch that collects
  unrelated work.
- When a change needs another that is still in review, base its branch on
  that one and say so in the pull request ("Stacked on #92"). Retarget it to
  `main` once the first one merges.
- Do not push to someone else's branch without asking them.

## Pull requests

- Keep a pull request to one change a reviewer can read in one sitting: aim
  for under about 400 changed lines, not counting fixtures, assets and
  generated files. Split a move or rename from the change that follows it.
- Open it as a draft while it is in progress, and mark it ready when CI
  passes and you have checked it yourself.
- Fill in the template: the issue it closes, what changed, how it was tested
  on each platform it touches, and screenshots for anything on screen.
- Update the documents for the area in the same pull request (see the table
  in `AGENTS.md`).
- Every pull request needs one approval from someone who did not write it,
  and passing CI. The author merges once both are there.
- Pull requests are squash merged, so the title becomes the commit on
  `main`. Write the title as what the app now does.

## Reviews

- Review the behaviour first: does it do what the issue asked, on every
  platform it touches, and does it keep the rules in `AGENTS.md`? Style comes
  last.
- Mark a comment that should not block the merge as a suggestion or "nit".
- Answer every comment, by changing the code or saying why not. The reviewer
  resolves the conversation.

## Work done with an AI agent

Agents follow the same flow. The person who opens the pull request has read
the change and answers for it. A comment, issue or pull request description
an agent drafted says so at the top.
