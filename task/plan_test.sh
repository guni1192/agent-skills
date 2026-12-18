#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")" && pwd)
plan="${root}/plan.sh"
fail=0

check() {
  local name="$1" expected="$2"
  shift 2
  local actual status
  set +e
  actual=$("$plan" "$@" 2>/dev/null)
  status=$?
  set -e
  if [[ "$expected" == "FAIL" ]]; then
    if [[ $status -eq 0 ]]; then
      echo "FAIL ${name}: expected failure, got: ${actual}" >&2
      fail=1
    fi
    return
  fi
  if [[ $status -ne 0 || "$actual" != "$expected" ]]; then
    echo "FAIL ${name}: expected [${expected}] got [${actual}] status ${status}" >&2
    fail=1
  fi
}

check "symbolic-ref short name" main branch-name origin/main
check "already short" main branch-name main
check "full remote ref" main branch-name refs/remotes/origin/main
check "reject nested branch" FAIL branch-name origin/feature/foo

check "https repo" org/repo github-repo "https://github.com/Org/Repo"
check "www and dot git" org/repo github-repo "https://www.github.com/Org/Repo.git"
check "pull url" org/repo github-repo "https://github.com/Org/Repo/pull/123/files?diff=split"
check "ssh remote" org/repo github-repo "git@github.com:Org/Repo.git"
check "ssh scheme" org/repo github-repo "ssh://git@github.com/org/repo.git"
check "not github" FAIL github-repo "https://gitlab.com/org/repo"
check "www still github" org/repo github-repo "https://www.github.com/org/repo/pull/3"

check "same repo ssh vs https" org/repo same-repo "https://www.GitHub.com/Org/Repo/pull/1" "git@github.com:org/repo.git"
check "same repo nameWithOwner" org/repo same-repo "https://github.com/org/repo/pull/1" "Org/Repo"
check "different repo" FAIL same-repo "https://github.com/org/repo/pull/1" "git@github.com:org/other.git"

check "pr number" 123 pr-number "https://www.github.com/org/repo/pull/123/files"
check "pr not issue" FAIL pr-number "https://github.com/org/repo/issues/45"
check "issue number" 45 issue-number "https://github.com/org/repo/issues/45#comment"
check "issue not pr" FAIL issue-number "https://github.com/org/repo/pull/123"

check "session label" agent-skills-review-pr-123 session-label agent-skills review-pr-123
check "session label spaces" my-repo-plan-issue-45 session-label "My Repo" plan-issue-45

skill="${root}/SKILL.md"
if grep -q 'origin/<default-branch>' "$skill"; then
  echo "FAIL skill still prefixes origin/ onto a value that may already include it" >&2
  fail=1
fi
if grep -q -- '--dangerously-skip-permissions' "$skill" && grep -q 'claude --dangerously-skip-permissions' "$skill"; then
  echo "FAIL skill launches claude with --dangerously-skip-permissions" >&2
  fail=1
fi
if ! grep -q 'git fetch origin main' "$skill"; then
  echo "FAIL skill is missing the concrete default-branch fetch example" >&2
  fail=1
fi
if ! grep -q -- '--setting-sources user' "$skill"; then
  echo "FAIL skill does not keep pull-request checkouts off project settings" >&2
  fail=1
fi
if grep -q 'Bash(rex \*)' "$skill"; then
  echo "FAIL skill still allows every rex command" >&2
  fail=1
fi

if [[ $fail -ne 0 ]]; then
  exit 1
fi
echo "ok"
