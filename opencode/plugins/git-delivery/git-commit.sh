#!/usr/bin/env bash
# Preview the Git index and commit it with the GitHub Delivery message format.
set -euo pipefail

fail() {
  local status=$1
  shift
  local level='[ERROR]'
  if [[ -t 2 && ${TERM:-dumb} != dumb && ! ${NO_COLOR+x} ]]; then
    level=$'\033[31m[ERROR]\033[0m'
  fi
  printf '%s %s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$level" "$*" >&2
  exit "$status"
}

die() {
  fail 1 "$@"
}

invalid_message() {
  fail 3 "$@"
}

check_repository() {
  local state
  git rev-parse --show-toplevel > /dev/null || die 'Run this in a Git working tree.'
  branch=$(git symbolic-ref --quiet HEAD) || die 'Check out a branch before committing.'
  branch=${branch#refs/heads/}
  head=$(git rev-parse --verify --quiet HEAD || printf '%s' '-')

  for state in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-apply rebase-merge sequencer; do
    if [[ -e $(git rev-parse --git-path "$state") ]]; then
      die 'Finish the Git operation already in progress before using /git-commit.'
    fi
  done
}

branch_tickets() {
  local rest=$branch tickets='' token match right
  local pattern='(^|[^[:alnum:]])(SRE-[0-9]+)($|[^[:alnum:]])'
  while [[ $rest =~ $pattern ]]; do
    match=${BASH_REMATCH[0]}
    token=${BASH_REMATCH[2]}
    right=${BASH_REMATCH[3]}
    if [[ " $tickets " != *" $token "* ]]; then
      tickets=${tickets:+$tickets }$token
    fi
    [[ -n $right ]] || break
    # Reuse the separator so adjacent tickets (SRE-1-SRE-2) both match.
    rest=$right${rest#*"$match"}
  done
  printf '%s\n' "$tickets"
}

prepare() {
  local mode=$1 base tree
  shift
  case ${1:-} in
    '')
      [[ $# -eq 0 ]] || die 'Use /git-commit with -a, --all, or -- <paths>.'
      ;;
    -a | --all)
      [[ $# -eq 1 ]] || die '-a and --all cannot be combined with paths.'
      git add --all
      ;;
    --)
      shift
      [[ $# -gt 0 ]] || die 'Specify at least one path to stage.'
      git diff --cached --quiet --no-ext-diff --ignore-submodules=none ||
        die 'The index already has changes. Run /git-commit to commit those first.'
      git --literal-pathspecs add -- "$@"
      ;;
    *) die 'Use /git-commit with -a, --all, or -- <paths>.' ;;
  esac

  tree=$(git write-tree)
  if [[ $head == - ]]; then
    base=$(git hash-object -t tree -w --stdin < /dev/null)
  else
    base=$(git rev-parse "$head^{tree}")
  fi
  if [[ $base == "$tree" ]]; then
    printf 'Nothing staged. Use /gc -- <paths> or /gc -a to stage and commit changes.\n'
    git status --porcelain=v1 --untracked-files=all | sed -n '1,30p;31s/.*/(more paths omitted)/p'
    return 2
  fi

  printf '%s\n' "$branch" "$head" "$tree"
  branch_tickets
  git -c core.quotePath=true diff --no-color --no-relative --no-ext-diff --no-textconv --ignore-submodules=none \
    --stat=100,65,24 --compact-summary "$base" "$tree"
  if [[ $mode == prepare && $head != - ]]; then
    printf '\nRecent subjects (style examples):\n'
    git log -3 --no-show-signature --no-notes --format='%<(90,trunc)%s' "$head"
  fi
}

check_snapshot() {
  local tree
  tree=$(git write-tree)
  if [[ $branch != "$1" || $head != "$2" || $tree != "$3" ]]; then
    die 'The branch, HEAD, or staged changes changed. Run the commit command again.'
  fi
}

staged_patch() {
  local tree=$3 context=$4 base
  [[ $context =~ ^([0-9]|10)$ ]] || die 'Invalid staged patch context.'
  check_snapshot "$@"
  if [[ $head == - ]]; then
    base=$(git hash-object -t tree -w --stdin < /dev/null)
  else
    base=$(git rev-parse "$head^{tree}")
  fi
  local diff=(
    git "--attr-source=$tree" -c core.quotePath=true -c diff.suppressBlankEmpty=false diff
    --no-ext-diff --no-textconv --no-color --no-relative --no-renames --ignore-submodules=none
  )
  # Raw, NUL-delimited paths are checked separately from the printable patch.
  "${diff[@]}" --raw -z "$base" "$tree"
  printf '\0'
  "${diff[@]}" --patch --src-prefix=a/ --dst-prefix=b/ --submodule=short --word-diff=none \
    --output-indicator-new=+ --output-indicator-old=- --output-indicator-context=' ' \
    --unified="$context" --inter-hunk-context=0 "$base" "$tree"
}

format_message() {
  local ticket=$1 draft=$2 model=$3 mode=$4 subject body
  local subject_pattern='^[A-Za-z][A-Za-z0-9-]*(\([^()[:space:]]+\))?!?: [^[:space:]].*$'
  local model_pattern='^[A-Za-z0-9][A-Za-z0-9._:/+@-]*$'
  local blocked='(\[(ai-generated\]|agent:|opencode\])|^[[:blank:]]*(assisted-by|model|reviewed-by)[[:blank:]]*[:=])'
  local filler='^[[:space:]]*(todo|tbd|n/?a|placeholder|updates?|changes?|misc(ellaneous)?|updated files|updated code|made changes|various changes|no details)[.!]?[[:space:]]*$'

  subject=${draft%%$'\n'*}
  if [[ ! $subject =~ $subject_pattern || $subject =~ [[:cntrl:]] || ${#subject} -gt 120 ]]; then
    invalid_message 'Use a conventional subject (type(scope): summary) of at most 120 characters, without a ticket prefix.'
  fi
  if [[ $mode == *-compact ]]; then
    if [[ $draft != "$subject" || -n $model ]] || grep -Eiq "$blocked" <<< "$subject"; then
      invalid_message 'A compact commit must contain only a conventional subject without markers or trailers.'
    fi
    if [[ -n $ticket ]]; then printf '[%s] ' "$ticket"; fi
    printf '%s\n' "$subject"
    return
  fi

  if [[ $draft != "$subject"$'\n\n'* ]]; then
    invalid_message 'Leave a blank line after the subject, then describe what actually changed in the staged diff.'
  fi
  body=${draft#*$'\n\n'}
  if [[ ${body//$'\n'/} =~ [[:cntrl:]] ]]; then
    invalid_message 'Use plain text and newlines in the body, without control characters.'
  fi
  while [[ $body == *$'\n' ]]; do body=${body%$'\n'}; done
  if [[ ! $body =~ [[:alnum:]] || $body == "$subject" || $body == "${subject#*: }" ]] ||
    grep -Eiq "$filler" <<< "${body//$'\n'/ }"; then
    invalid_message 'Describe specific staged changes in the body, not a placeholder or a repeat of the subject.'
  fi
  if grep -Eiq "$blocked" <<< "$draft"; then
    invalid_message 'Do not add legacy markers or write provenance/review trailers by hand.'
  fi
  [[ -z $model || $model =~ $model_pattern ]] || die 'Invalid model ID from the commit client.'

  if [[ -n $ticket ]]; then printf '[%s] ' "$ticket"; fi
  printf '%s' "$draft"
  if [[ $draft != *$'\n' ]]; then printf '\n'; fi
  if [[ -n $model ]]; then
    if [[ $draft != *$'\n\n' ]]; then printf '\n'; fi
    printf 'Model: %s\n' "$model"
  fi
}

main() {
  local branch head action=${1:-} tickets ticket draft model extra='' message
  [[ $# -gt 0 ]] || die 'Expected a Git delivery action.'
  shift
  check_repository
  case $action in
    prepare | prepare-ai) prepare "$action" "$@" ;;
    patch)
      [[ $# -eq 4 ]] || die 'Expected patch <branch> <head> <tree> <context>.'
      staged_patch "$@"
      ;;
    message | commit | message-compact | commit-compact)
      [[ $# -eq 4 ]] || die "Expected $action <branch> <head> <tree> <ticket>."
      check_snapshot "$@"
      tickets=$(branch_tickets)
      ticket=$4
      if [[ -n $tickets ]]; then
        [[ $ticket =~ ^SRE-[0-9]+$ && " $tickets " == *" $ticket "* ]] ||
          die "Select a ticket from the current branch: $tickets."
      elif [[ -n $ticket ]]; then
        die 'The current branch has no SRE ticket.'
      fi
      # NUL-framed stdin keeps multiline text intact and out of process arguments.
      if ! IFS= read -r -d '' draft || ! IFS= read -r -d '' model ||
        IFS= read -r -d '' extra || [[ -n $extra ]]; then
        die 'Invalid commit message input from the commit client.'
      fi
      # A sentinel keeps command substitution from stripping the message's final newlines.
      message=$(format_message "$ticket" "$draft" "$model" "$action" || exit "$?"; printf '.') || exit "$?"
      message=${message%.}
      if [[ $action == message || $action == message-compact ]]; then
        printf '%s' "$message"
      else
        printf '%s' "$message" | git commit --cleanup=verbatim -F -
      fi
      ;;
    *) die 'Expected a Git delivery action.' ;;
  esac
}

main "$@"
