#!/usr/bin/env bash
# Integration workflow: every task in its own worktree, only a green build moves main.
#
#   tools/integrate.sh start <name>   new branch task/<name> from origin/main in .claude/worktrees/<name>
#   tools/integrate.sh ready <name>   all committed? then task/<name> -> ready/<name>
#   tools/integrate.sh status         ready branches, open tasks, loose changes
#   tools/integrate.sh build [br...]  origin/main + all ready/* (or the given branches) into
#                                     .claude/worktrees/_integration, regenerate data, run the checks
#   tools/integrate.sh live [br...]   build, and if everything is green ship at once (the normal way)
#   tools/integrate.sh ship [--yes]   main = last green integration, push, clean up
#   tools/integrate.sh clean          delete finished ready/* branches and folders (ship does it too)
#   tools/integrate.sh play           optional: start the game from the integration folder
#
# Works the same for any agent or person: plain git, plain shell.
set -uo pipefail

ROOT="$(cd "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")" && pwd)"
TREES="$ROOT/.claude/worktrees"
INT="$TREES/_integration"
INT_BRANCH="integration/next"
REPORT="$TREES/_integration_report.txt"
GODOT="${GODOT:-godot}"
SCHWER="${SCHWER:-$ROOT/../tools/schwer.sh}"
META="resources/world/building_meta.json"
. "$(dirname "${BASH_SOURCE[0]}")/import_noise.sh"
cd "$ROOT" || exit 1

die() { echo "ERROR: $*" >&2; exit 1; }
say() { echo "==> $*"; }

# Run a heavy step inside the integration worktree via schwer.sh when available.
run_heavy() {
  if [ -x "$SCHWER" ]; then
    (cd "$INT" && "$SCHWER" "$@")
  else
    (cd "$INT" && "$@")
  fi
}

fetch() { git fetch -q origin || die "git fetch failed"; }

# Worktree folder of a branch ("" if none).
tree_of() {
  git worktree list --porcelain | awk -v b="refs/heads/$1" '
    /^worktree /{w=substr($0,10)} $0=="branch "b{print w}'
}

dirty() { [ -n "$(git -C "$1" status --porcelain --untracked-files=normal 2>/dev/null)" ]; }

cmd_start() {
  local name="${1:?name missing}"
  fetch
  git show-ref -q "refs/heads/task/$name" && die "task/$name exists already"
  git worktree add -q -b "task/$name" "$TREES/$name" origin/main || die "worktree failed"
  say "work in: $TREES/$name (branch task/$name)"
}

cmd_ready() {
  local name="${1:?name missing}" dir
  git show-ref -q "refs/heads/task/$name" || die "no branch task/$name"
  dir="$(tree_of "task/$name")"
  if [ -n "$dir" ] && dirty "$dir"; then
    git -C "$dir" status --short | head -20
    die "uncommitted changes in $dir: commit first"
  fi
  [ "$(git rev-list --count "origin/main..task/$name")" -gt 0 ] || die "task/$name has no commits"
  git branch -m "task/$name" "ready/$name" || die "rename failed"
  say "ready/$name waits for the next integration"
}

cmd_status() {
  fetch
  echo "Ready for integration:"
  git for-each-ref --format='%(refname:short)' 'refs/heads/ready/' | while read -r b; do
    echo "  $b  +$(git rev-list --count "origin/main..$b")  $(git log -1 --format='%cs %s' "$b")"
  done
  echo "Tasks in progress:"
  git for-each-ref --format='%(refname:short)' 'refs/heads/task/' | while read -r b; do
    local d; d="$(tree_of "$b")"
    local mark=""; [ -n "$d" ] && dirty "$d" && mark="  (UNCOMMITTED changes)"
    echo "  $b  +$(git rev-list --count "origin/main..$b")$mark"
  done
  echo "Other branches with unmerged commits:"
  git for-each-ref --format='%(refname:short)' refs/heads | grep -v -E '^(main|task/|ready/|integration/)' |
    while read -r b; do
      git merge-base origin/main "$b" >/dev/null 2>&1 || continue  # unrelated old history
      git merge-base --is-ancestor "$b" main && continue  # already in local main
      local n; n="$(git rev-list --count "origin/main..$b")"
      [ "$n" -gt 0 ] && echo "  $b  +$n  $(git log -1 --format='%cs %s' "$b")"
    done
  echo "Main checkout ($ROOT): branch $(git branch --show-current)"
  if dirty "$ROOT"; then
    echo "  UNCOMMITTED changes (someone works outside a task folder):"
    git status --short | head -15 | sed 's/^/    /'
  fi
  [ -f "$REPORT" ] && { echo "Last integration:"; sed 's/^/  /' "$REPORT"; }
  return 0
}

# Lint findings as "file: message" (no line numbers), for a folder.
lint_of() {
  (cd "$1" && gdlint src tests tools 2>&1 | grep 'Error:' | sed -E 's/:[0-9]+:/:/' | sort)
}

# Only one build or ship at a time (they share the integration folder).
lock() {
  local l="$TREES/_integration.lock"
  [ "$(cat "$l/pid" 2>/dev/null)" = "$$" ] && return 0  # live: build and ship in one run
  mkdir -p "$TREES"
  if ! mkdir "$l" 2>/dev/null; then
    kill -0 "$(cat "$l/pid" 2>/dev/null)" 2>/dev/null && die "another build/ship runs (PID $(cat "$l/pid")): wait"
    rm -rf "$l" && mkdir "$l"  # stale lock
  fi
  echo $$ >"$l/pid"
  trap 'rm -rf "$TREES/_integration.lock"' EXIT
}

# The repository is public: no keys and no private words in new lines or commit texts.
# Private words (names, hosts, home paths) stay local: one regular expression per line in
# .git/info/private-patterns. The generated license list names the authors of third-party
# packages, which the licenses require: it is checked for keys, but not for private words.
LICENSE_LIST="resources/lizenzen/rust_pakete.json"
leaks_of() {
  local range="$1" words="$ROOT/.git/info/private-patterns" text
  local others=(-- . ":(top,exclude)$LICENSE_LIST")
  local keys='BEGIN [A-Z ]*PRIVATE KEY|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|AKIA[0-9A-Z]{16}|sk-ant-[A-Za-z0-9_-]{20,}'
  text="$(mktemp)"
  # Every commit counts (all of them become public), plus the sum for merge resolutions.
  { git log -p --no-color --format='+%s%n%b' "$range"; git diff --no-color "${range/../...}"; } |
    grep -a -E '^[^ @-]' >"$text"
  grep -a -n -E "$keys" "$text" | cut -c1-60 | sed 's/^/key: /'
  { git log --no-color --format='+%s%n%b' "$range"
    git log -p --no-color --format= "$range" "${others[@]}"
    git diff --no-color "${range/../...}" "${others[@]}"; } | grep -a -E '^[^ @-]' >"$text"
  [ -s "$words" ] && grep -a -n -i -E -f "$words" "$text" | cut -c1-160 | sed 's/^/private: /'
  rm -f "$text"
}

cmd_build() {
  lock
  [ -x "$SCHWER" ] || command -v "$GODOT" >/dev/null || die "godot not found (set GODOT=...)"
  fetch
  local branches=("$@")
  if [ ${#branches[@]} -eq 0 ]; then
    while read -r b; do branches+=("$b"); done < <(git for-each-ref --format='%(refname:short)' 'refs/heads/ready/')
  fi
  [ -d "$INT" ] && { git worktree remove --force "$INT" || die "cannot remove $INT"; }
  local base_sha; base_sha="$(git rev-parse --short origin/main)"  # fixed now: pushes may follow
  git worktree add -q -B "$INT_BRANCH" "$INT" "$base_sha" || die "integration worktree failed"
  local merged=() skipped=() b
  for b in "${branches[@]}"; do
    if git -C "$INT" merge -q --no-ff --no-edit "$b" >/dev/null 2>&1; then
      merged+=("$b"); continue
    fi
    # Only generated data in conflict: take the branch side, it is rebuilt below.
    local bad; bad="$(git -C "$INT" diff --name-only --diff-filter=U | grep -v -x "$META")"
    if [ -z "$bad" ]; then
      git -C "$INT" checkout -q --theirs "$META" && git -C "$INT" add "$META"
      git -C "$INT" commit -q --no-edit && { merged+=("$b"); continue; }
    fi
    git -C "$INT" merge --abort
    skipped+=("$b (conflict: $(echo "$bad" | tr '\n' ' '))")
  done

  say "library, import and building meta"
  # The first import after a merge is the only one that reports broken models; keep its errors.
  local imp="$TREES/_integration_import.log" import_errors
  run_heavy bash -c 'tools/native_build.sh && "${GODOT:-godot}" --headless --path . --import && "${GODOT:-godot}" --headless --path . -s res://tools/dev/building_meta.gd' >"$imp" 2>&1
  grep BUILDING_META "$imp"
  local ignore="$TREES/_integration_ignore.txt" ignored
  gone_uid_messages "$INT" "$base_sha" >"$ignore"
  ignored="$(grep -a -x -F -f "$ignore" "$imp" | sort | uniq -c)"
  import_errors="$(grep -a -v -x -F -f "$ignore" "$imp" | grep -a -E 'SCRIPT ERROR|Parse Error|Compile Error|ERROR:' | sort | uniq -c | sort -rn | head -10)"
  if ! git -C "$INT" diff --quiet -- "$META"; then
    git -C "$INT" commit -q -m "Regenerate building meta after integration" -- "$META"
  fi

  say "checks (tools/check.sh)"
  local log="$TREES/_integration_check.log" result="FAILED"
  run_heavy ./tools/check.sh >"$log" 2>&1
  local new_lint="" fmt="" leaks
  if grep -q '==> 3/3' "$log"; then
    # Tests passed. Lint always runs here: build hosts may lack gdtoolkit and skip it.
    # Old findings are allowed, new ones compared to origin/main are not.
    local base; base="$(mktemp -d)"
    git archive origin/main src tests tools gdlintrc | tar -x -C "$base"
    new_lint="$(comm -13 <(lint_of "$base") <(lint_of "$INT"))"
    fmt="$(cd "$INT" && gdformat --check src tests tools 2>&1 | grep 'would reformat')"
    rm -rf "$base"
    result="GREEN"
    if ! command -v gdlint >/dev/null || ! command -v gdformat >/dev/null; then
      result="FAILED: gdtoolkit missing on this machine"
    elif [ -n "$new_lint$fmt" ]; then
      result="FAILED: new lint/format findings"
      printf '%s\n%s\n' "$fmt" "$new_lint" >>"$log"
    fi
  fi
  [ -n "$import_errors" ] && result="FAILED: import errors"
  leaks="$(leaks_of "origin/main..$INT_BRANCH")"
  [ -n "$leaks" ] && result="FAILED: private words or keys in the new commits"

  {
    echo "built:   $(date '+%F %T') from origin/main $base_sha"
    echo "head:    $(git rev-parse "$INT_BRANCH")"
    echo "result:  $result"
    echo "merged:  ${merged[*]:-none}"
    [ ${#skipped[@]} -gt 0 ] && printf 'skipped: %s\n' "${skipped[@]}"
    echo "log:     $log"
    [ -n "$ignored" ] && printf 'note:    ignored, about deleted and unused files:\n%s\n' "$ignored"
  } >"$REPORT"
  cat "$REPORT"
  case "$result" in GREEN*) ;; *)
      if [ -n "$leaks$import_errors" ]; then printf '%s\n%s\n' "$leaks" "$import_errors" | grep . | head -30
      elif [ -n "$new_lint$fmt" ]; then printf '%s\n%s\n' "$fmt" "$new_lint" | grep .
      else grep -E -A2 '  FAIL |^ERROR: [A-Z].*(does not build|reports|tests failed|time limit)' "$log" | head -30; fi
      exit 1 ;;
  esac
}

# Deletes every ready/* branch that is completely in origin/main, with its folder. Left alone:
# task/* (may just have started), folders with uncommitted files, folders a program works in
# (the next run gets them). Name and commit go to a log, so a branch can be restored.
cmd_clean() {
  local b d sha cwds log="$TREES/_cleaned.log"
  cwds="$(lsof -a -d cwd -Fn 2>/dev/null | sed -n 's/^n//p')"
  [ -n "$cwds" ] || { echo "NOTE: cannot see running programs, nothing cleaned"; return 0; }
  while read -r b; do
    [ -n "$b" ] || continue
    sha="$(git rev-parse "refs/heads/$b")"
    git merge-base --is-ancestor "$sha" origin/main || continue
    d="$(tree_of "$b")"
    if [ -n "$d" ]; then
      case "$d" in "$TREES"/*) ;; *) echo "NOTE: $b kept, checked out in $d"; continue ;; esac
      if dirty "$d"; then echo "NOTE: $b kept, uncommitted files in $d"; continue; fi
      if awk -v d="$d" '$0==d || index($0, d "/")==1 {f=1} END {exit !f}' <<<"$cwds"; then
        echo "NOTE: $b kept, a program works in $d"; continue
      fi
      git worktree remove "$d" || { echo "NOTE: $b kept, folder not removable"; continue; }
    fi
    echo "$(date '+%F %T') $b $sha" >>"$log"
    git branch -q -D "$b" && say "cleaned $b"
  done < <(git for-each-ref --format='%(refname:short)' refs/heads/ready/)
  return 0
}

cmd_live() {
  cmd_build "$@"  # ends the script if not green
  grep -q '^merged:  none' "$REPORT" && die "nothing to ship"
  cmd_ship --yes
}

cmd_play() {
  [ -d "$INT" ] || die "no integration build: tools/integrate.sh build"
  if [ "$(uname -s)" = "Darwin" ] && [ -d "$INT/native/rust" ] && [ ! -f "$INT/native/bin/libnivo_city_native.dylib" ]; then
    say "building local macOS native extension"
    "$INT/tools/native_build.sh" || die "native build failed"
  fi
  say "starting the game from $INT"
  "$GODOT" --path "$INT" >/dev/null 2>&1 &
}

cmd_ship() {
  lock
  [ -f "$REPORT" ] || die "no integration build"
  grep -q '^result:  GREEN' "$REPORT" || die "last integration is not green"
  fetch
  local built; built="$(awk '/^built:/{print $NF}' "$REPORT")"
  [ "$(git rev-parse --short origin/main)" = "$built" ] || die "origin/main moved since the build: build again"
  [ "$(git rev-parse "$INT_BRANCH")" = "$(awk '/^head:/{print $2}' "$REPORT")" ] ||
    die "$INT_BRANCH changed after the build: build again"
  dirty "$ROOT" && die "main checkout has uncommitted changes: put them in a task first"
  if [ "${1:-}" != "--yes" ]; then
    git log --oneline "origin/main..$INT_BRANCH" | head -30
    read -r -p "Push these commits to origin/main? (yes/no) " a
    [ "$a" = "yes" ] || die "stopped"
  fi
  git push origin "$INT_BRANCH:main" || die "push failed (someone pushed meanwhile? build again)"
  # Commits someone put straight on local main are kept as a ready branch, not lost.
  if [ "$(git rev-list --count "$INT_BRANCH..main")" -gt 0 ]; then
    local keep; keep="ready/from-main-$(date +%Y%m%d-%H%M%S)"
    git branch "$keep" main
    echo "NOTE: local main had commits outside the integration; kept as $keep (next build)"
  fi
  if [ "$(git branch --show-current)" = "main" ]; then
    git reset -q --keep "$INT_BRANCH" || die "cannot move local main"
  else
    git branch -f main "$INT_BRANCH"
  fi
  cmd_clean
  git worktree remove --force "$INT"
  say "shipped $(git rev-parse --short main)"
}

case "${1:-status}" in
  start) shift; cmd_start "$@" ;;
  ready) shift; cmd_ready "$@" ;;
  status) cmd_status ;;
  build) shift; cmd_build "$@" ;;
  live) shift; cmd_live "$@" ;;
  clean) fetch; cmd_clean ;;
  play) cmd_play ;;
  ship) shift; cmd_ship "$@" ;;
  *) sed -n '2,13p' "$0"; exit 2 ;;
esac
