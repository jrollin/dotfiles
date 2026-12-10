#!/bin/bash
# PostToolUse(Bash) and SessionEnd hook: records "<number>\t<owner/repo>" of the PR read with gh pr, for the status line
dir="${TMPDIR:-/tmp}/claude-review-pr"
sid="" event="" cmd="" cwd=""
eval "$(jq -r '
  @sh "sid=\(.session_id // "")",
  @sh "event=\(.hook_event_name // "")",
  @sh "cmd=\(.tool_input.command // "")",
  @sh "cwd=\(.cwd // "")"
' 2>/dev/null)"
# session id becomes a file name
[[ "$sid" =~ ^[A-Za-z0-9_-]+$ ]] || exit 0
repo_re='^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$'

clear_record() { [ -O "$dir" ] && rm -f "$dir/$sid" "$dir/$sid".*; }

if [ "$event" = "SessionEnd" ]; then
  clear_record
  exit 0
fi

# folder gh ran in: .cwd is read after the command, so it already includes a relative cd
run_dir() {
  local d
  d=$(grep -oE '(^|[;&|(])[[:space:]]*cd[[:space:]]+[^;&|()[:space:]]+' <<<"$1" | tail -n 1 | sed -E 's/.*cd[[:space:]]+//')
  d=${d//[\"\']/}
  case "$d" in
    *'$'* | -) return 1 ;;
    /*) printf '%s' "$d" ;;
    "~"*) printf '%s' "$HOME${d#\~}" ;;
    *) printf '%s' "$cwd" ;;
  esac
}

# repo gh pr used: default repo, else the only remote, else ask GitHub (about 1s)
resolve_repo() {
  local d=$1 r remotes
  r=$(cd "$d" 2>/dev/null && gh repo set-default --view 2>/dev/null)
  [[ "$r" =~ $repo_re ]] && printf '%s' "$r" && return
  remotes=$(git -C "$d" remote 2>/dev/null)
  if [ -n "$remotes" ] && [[ "$remotes" != *$'\n'* ]]; then
    r=$(git -C "$d" remote get-url "$remotes" 2>/dev/null)
    [[ "${r%.git}" =~ github\.com[:/]([^/:]+/[^/:]+)$ ]] && printf '%s' "${BASH_REMATCH[1]}" && return
  fi
  (cd "$d" 2>/dev/null && gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null)
}

# quoted text holding spaces or separators is masked in left-to-right pairs; heredoc bodies are not
masked=$(perl -0777 -pe 's/("[^"]*"|\x27[^\x27]*\x27)/ $1 =~ m{[\s|;&]} ? "_" : $1 /ge' <<<"$cmd")

# own work (new branch, commit, new PR) ends the review shown in the status line
cmd_start='(^|[;&|(`[:space:]])'
work_re="${cmd_start}git( -C [^[:space:]]+)? (checkout -[bB]|switch -[cC]|commit)([[:space:]]|$)|${cmd_start}gh pr create([[:space:]]|$)"
[[ "$masked" =~ $work_re ]] && clear_record

number="" repo="" prefix="" match_prefix=""
nl=$'\n'
rest=$masked
while [[ "$rest" == *"gh pr "* ]]; do
  # command text before this gh pr, back to the previous separator: holds an inline GH_REPO=
  lead=${rest%%gh pr *}
  lead=${lead##*[|;&(\`"${nl}"]}
  prefix+="${rest%%gh pr *}gh pr "
  rest=${rest#*gh pr }
  seg=${rest%%[|;&)\`"${nl}"]*}
  read -ra toks <<<"$seg"
  # a review reads the diff; gh pr view alone is usually a metadata lookup
  case "${toks[0]}" in diff | review | checkout) ;; *) continue ;; esac
  n="" r=""
  [[ "$lead" =~ GH_REPO=([^[:space:]]+) ]] && r=${BASH_REMATCH[1]//[\"\']/}
  for ((i = 1; i < ${#toks[@]}; i++)); do
    t=${toks[i]//[\"\']/}
    case "$t" in
      -R | --repo) r=${toks[i + 1]//[\"\']/} && ((i++)) ;;
      --repo=*) r=${t#--repo=} ;;
      # flag values may hold digits that are not the PR number
      --json | -q | --jq | -t | --template | -b | --body | -F | --body-file) ((i++)) ;;
      *)
        if [ -z "$n" ] && [[ "$t" =~ ^#?([0-9]+)$ ]]; then
          n=${BASH_REMATCH[1]}
        elif [ -z "$n" ] && [[ "$t" =~ github\.com/([^/]+/[^/]+)/pull/([0-9]+) ]]; then
          r=${BASH_REMATCH[1]} n=${BASH_REMATCH[2]}
        fi
        ;;
    esac
  done
  # an unexpanded or host-prefixed repo would make the status line query the wrong PR
  [ -n "$r" ] && ! [[ "$r" =~ $repo_re ]] && continue
  [ -n "$n" ] && number=$n repo=$r match_prefix=$prefix
done
[ -z "$number" ] && exit 0

if [ -z "$repo" ]; then
  d=$(run_dir "$match_prefix") || exit 0
  repo=$(resolve_repo "$d")
fi
[[ "$repo" =~ $repo_re ]] || exit 0

# private folder: on a shared /tmp another user must not feed the status line
[ -d "$dir" ] || mkdir -m 700 "$dir" 2>/dev/null
[ -O "$dir" ] || exit 0
printf '%s\t%s\n' "$number" "$repo" >"$dir/$sid"
exit 0
