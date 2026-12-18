---
name: task
description: Create one development task from the current git repo as a worktree, and start claude (default) or grok in a Rex session named for that task. Use from the orchestration Rex session for requests such as reviewing a URL or carrying out a task plan (「レビューして」「計画を進めて」).
argument-hint: "[--agent claude|grok] <request>"
allowed-tools: Read, Glob, Grep, Bash(git rev-parse *), Bash(git worktree *), Bash(git fetch *), Bash(git status *), Bash(git symbolic-ref *), Bash(git remote *), Bash(git branch *), Bash(git show-ref *), Bash(mkdir *), Bash(gh repo view *), Bash(gh pr view *), Bash(gh issue view *), Bash(rex *)
---

# task

Create one development task and hand it to a worker agent. The worker gets its own git worktree and its own Rex session. This skill stops once the worker has the prompt. It does not wait for the work, review the result, merge, or close the session.

## When to use

- The user, from the orchestration Rex session, hands off one piece of work
- A URL plus a request, for example:
  - `https://github.com/org/repo/pull/123 これをレビューしてほしい`
  - `--agent grok https://github.com/org/repo/issues/45 このタスクの計画を進めてほしい`
- The user runs `/task`

## Arguments

- `--agent claude` or `--agent grok`. The flag may appear anywhere in the argument. Omitted means `claude`. Any other value is an error; do not substitute.
- Everything else is the task request. It must be non-empty. Keep it verbatim, including the URL and the user's language.

## Rex

The `rex` skill from `rex skill setup` is installed. Before the first `rex` command in this turn, follow that skill: run `rex __internal skill` and use the guide it prints. Do not restate or invent Rex flags here. If that command fails, fall back the way the `rex` skill says (`rex whoami --json`, then `rex --help`).

This skill only decides what to create:

- Stay in the current Rex session. That session is the orchestration session. Do not launch the worker there, do not rename it, and do not move the user's client (`session.select`, `rex focus`, or anything else that changes which session is on screen).
- The worker's session is the one labeled with this task's slug. Create it only when no session has that label. If one already does, stop and report it. If more than one does, stop; the label is ambiguous.
- Name that session and its first window with the slug. Rex's own naming rule (name the session after the task, and name only the window when the session is already shared) is already satisfied by a new session that contains only this task.
- Target the worker by the session id returned at creation. Inside a pane, Rex scopes lookups to `REX_SESSION`; a later `rex` command aimed at the worker has to name that session explicitly.

## Instructions

1. **Require Rex and a git repo.**
   - `REX_SESSION` must be set. If it is not, stop and say this skill runs from the orchestration Rex session.
   - The current directory must belong to a git worktree (`git rev-parse --show-toplevel`). If it does not, stop. Do not clone a repository.
   - A dirty current worktree is fine. Do not commit, stash, or switch it.

2. **Resolve the repository the worktree comes from.**
   - The new worktree is always another checkout of the repository that contains the current directory, even when the current directory is already a linked worktree.
   - The main checkout is the first path in `git worktree list`. `<repo>` is the basename of that path. Place the new worktree next to the main checkout, not next to the current linked worktree and not inside either checkout.
   - If `git rev-parse --is-bare-repository` is `true`, stop.
   - A `https://github.com/<owner>/<repo>/...` URL must name this repository. Compare `<owner>/<repo>` with `gh repo view --json nameWithOwner`. If it names a different repository, stop, and tell the user to run `/task` from that repo's checkout. Do not clone, and do not create a worktree of the current repo for another repo's pull request.
   - If `gh` cannot identify the current repo, compare the URL with `git remote get-url origin`. If those also disagree, stop the same way.
   - A URL that is not a `github.com/<owner>/<repo>` path is only part of the prompt. If there is no URL, skip this check.

3. **Name the task with one ascii slug.**
   - Lowercase kebab-case: `[a-z0-9-]`, no slashes, collapsed dashes, trimmed, at most 48 characters.
   - Use the request's intent and target, not the whole sentence. The request may be Japanese; the slug stays ascii.
     - A review (`review`, `レビュー`) of pull request N: `review-pr-N`
     - Carrying out a plan (`計画`, `plan`, `実装`, `implement`) for issue N: `plan-issue-N`
     - Otherwise: a short intent word plus the PR or issue number when the URL has one, or two or three words from the request when it does not
   - When one `gh pr view` or `gh issue view` call returns a title, append up to two kebab-case words from that title (`review-pr-123-login-redirect`). If the call fails, keep the slug without the title and continue.
   - This slug is the worktree directory name, the branch name, the Rex session label, and the window label.

4. **Refuse collisions before creating anything.**
   - Stop if any of these already exist: the branch, the worktree path, a git worktree using that path, or a Rex session with that label.
   - Report which one exists. Do not add `-2`, delete, or reuse.

5. **Choose the start point, then create the worktree.**
   - Worktree path: `<parent-of-main-checkout>/<repo>.worktrees/<slug>`. Create the `<repo>.worktrees` directory if it is missing. Do not put the worktree inside a checkout.
   - Read the default branch from `git symbolic-ref --short refs/remotes/origin/HEAD` (for example `origin/main`). If `origin/HEAD` is unset, use `git remote show origin` and its `HEAD branch` line.
   - `git fetch` the start point. If the fetch fails, stop.
   - Review of a pull request in this repo: fetch `pull/<n>/head` and create the branch at that commit, so the worker sees the change under review:
     ```bash
     git fetch origin "pull/<n>/head"
     git worktree add -b <slug> <path> FETCH_HEAD
     ```
     Run the worktree command immediately after that fetch, before any other fetch can replace `FETCH_HEAD`.
   - Every other task, including "carry out the plan" for an issue: branch from the default branch.
     ```bash
     git fetch origin "<default-branch>"
     git worktree add -b <slug> <path> "origin/<default-branch>"
     ```
   - Do not use `gh pr checkout`. It would check out the pull request in the current worktree.
   - Do not use `git worktree add --force`.

6. **Start the worker in its Rex session.**
   - Command, with the worktree as the working directory. Do not use headless or print mode (`claude -p`, `grok -p`); the user must be able to open the session and type.
     - `claude`: `claude --permission-mode auto`
     - `grok`: `grok --permission-mode auto`
   - Auto mode is the only unattended permission mode. Do not pass `--dangerously-skip-permissions`, `--allow-dangerously-skip-permissions`, `--permission-mode bypassPermissions`, `--always-approve`, or `--yolo`.
   - Create a session labeled `<slug>` whose first window is labeled `<slug>`, running that command in the worktree, and keep the pane open if the command exits. Do not focus it and do not switch the client to it.
   - Read the session id and block id from the creation result. Remember them for the send.
   - If creation fails, leave the worktree in place, report the path and the Rex error, and stop. Do not remove the worktree automatically.

7. **Submit the task once the worker can take input.**
   - Using the `rex` skill, watch the new pane until its input is ready.
   - If the screen is a trust prompt and it names this worktree path, accept trust for that directory only.
   - If a dialog only asks to enable auto mode, accept it. If it offers bypass permissions, dangerously skip permissions, always-approve, or any broader grant, leave it and tell the user. Do the same for sign-in and any other dialog. Do not type the prompt over a dialog.
   - Submit one prompt, as a single paste-and-enter. Do not pass the prompt on the agent command line.
     ```text
     Work only in this worktree (<path>, branch <slug>).

     <the user's request, verbatim>
     ```
   - When the request is a review, add this line before the user's request: `Review and report findings. Do not push, merge, or open a pull request unless the request asks for that.`
   - If the submit fails, say so and include the prompt text so it can be sent by hand. Do not start a second agent.

8. **Report and stop.**
   - In the user's language, give: slug, agent, worktree path, branch, Rex session id, and window label.
   - Say that the prompt was submitted, or quote the reason it was not.
   - Do not poll the worker and do not switch Rex to it.

## Important notes

- One invocation creates one task. Parallel tasks are separate invocations, each with its own slug, worktree, and session.
- The worker starts in auto mode and keeps the user's credentials. The prompt is only the user's request plus the worktree line (and the review line when it is a review). Do not add extra process instructions.
- Never push, merge, or delete a worktree from this skill.
- Rex command syntax belongs to the installed `rex` skill. If a flag in a command you were about to run disagrees with `rex __internal skill` or `rex <command> --help`, follow the installed guide.
