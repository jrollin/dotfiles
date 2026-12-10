#!/bin/bash
# Format: [directory] with green brackets and white directory
# Fish shell compatible (no \] escape sequences)

input=$(cat)

# Extract all fields in a single jq call
if command -v jq >/dev/null 2>&1; then
  eval "$(echo "$input" | jq -r '
    def e: . // "" | tostring;
    @sh "current_dir=\(.workspace.current_dir // .cwd // "unknown" | e)",
    @sh "project_dir=\(.workspace.project_dir // "" | e)",
    @sh "version=\(.version // "" | e)",
    @sh "model_name=\(.model.display_name // "Claude" | e)",
    @sh "context_used=\(.context_window.used_percentage // "" | e)",
    @sh "total_input=\(.context_window.total_input_tokens // "" | e)",
    @sh "total_output=\(.context_window.total_output_tokens // "" | e)",
    @sh "context_window_size=\(.context_window.context_window_size // "" | e)",
    @sh "effort_level=\(.effort.level // "" | e)",
    @sh "thinking_enabled=\(.thinking.enabled // "" | e)",
    @sh "rate_5h=\(.rate_limits.five_hour.used_percentage // "" | e)",
    @sh "rate_5h_resets=\(.rate_limits.five_hour.resets_at // "" | e)",
    @sh "rate_7d=\(.rate_limits.seven_day.used_percentage // "" | e)",
    @sh "rate_7d_resets=\(.rate_limits.seven_day.resets_at // "" | e)",
    @sh "agent_name=\(.agent.name // "" | e)",
    @sh "pr_number=\(.pr.number // "" | e)",
    @sh "pr_review_state=\(.pr.review_state // "" | e)",
    @sh "pr_url=\(.pr.url // "" | e)",
    @sh "session_id=\(.session_id // "" | e)",
    @sh "lines_added=\(.cost.total_lines_added // "" | e)",
    @sh "lines_removed=\(.cost.total_lines_removed // "" | e)",
    @sh "git_worktree=\(.workspace.git_worktree // "" | e)",
    @sh "worktree_name=\(.worktree.name // "" | e)"
  ' 2>/dev/null)"
else
  # Bash fallback (minimal fields)
  current_dir=$(echo "$input" | grep -o '"workspace"[[:space:]]*:[[:space:]]*{[^}]*"current_dir"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"current_dir"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/' | sed 's/\\\\/\//g')
  [ -z "$current_dir" ] && current_dir=$(echo "$input" | grep -o '"cwd"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"cwd"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/' | sed 's/\\\\/\//g')
  [ -z "$current_dir" ] && current_dir="unknown"
  model_name=$(echo "$input" | grep -o '"model"[[:space:]]*:[[:space:]]*{[^}]*"display_name"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"display_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/')
  [ -z "$model_name" ] && model_name="Claude"
  context_used="" total_input="" total_output="" context_window_size=""
  effort_level="" thinking_enabled=""
  rate_5h="" rate_5h_resets="" rate_7d="" rate_7d_resets=""
  project_dir="" version="" agent_name="" git_worktree=""
  pr_number="" pr_review_state="" lines_added="" lines_removed=""
  worktree_name="" pr_url="" session_id=""
fi

format_tokens() {
  local tokens=$1
  if [ -z "$tokens" ] || [ "$tokens" -eq 0 ] 2>/dev/null; then
    echo ""
  elif [ "$tokens" -ge 1000000 ]; then
    awk "BEGIN {printf \"%.1fM\", $tokens/1000000}"
  elif [ "$tokens" -ge 1000 ]; then
    awk "BEGIN {printf \"%.1fk\", $tokens/1000}"
  else
    echo "$tokens"
  fi
}

input_tokens_fmt=$(format_tokens "$total_input")
output_tokens_fmt=$(format_tokens "$total_output")
ctx_size_fmt=$(format_tokens "$context_window_size")

dir_basename=$(basename "$current_dir")

project_basename=""
if [ -n "$project_dir" ] && [ "$project_dir" != "$current_dir" ]; then
  project_basename=$(basename "$project_dir")
fi

# Git branch and status
git_branch=""
git_status_icons=""
repo_name=""
incoming_added=""
incoming_removed=""
if git --no-optional-locks rev-parse --git-dir >/dev/null 2>&1; then
  git_branch=$(git --no-optional-locks branch --show-current 2>/dev/null || git --no-optional-locks rev-parse --short HEAD 2>/dev/null)
  # Common dir points at the main repo's .git even from a linked worktree
  git_common_dir=$(git --no-optional-locks rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
  [ -n "$git_common_dir" ] && repo_name=$(basename "$(dirname "$git_common_dir")")

  if ! git --no-optional-locks diff --quiet 2>/dev/null; then
    git_status_icons="${git_status_icons}*"
  fi
  if ! git --no-optional-locks diff --cached --quiet 2>/dev/null; then
    git_status_icons="${git_status_icons}+"
  fi

  upstream=$(git --no-optional-locks rev-parse --abbrev-ref @{upstream} 2>/dev/null)
  if [ -n "$upstream" ]; then
    # Throttled background fetch so ↓ tracks the remote; CLAUDE_STATUSLINE_FETCH_MIN=0 disables it
    fetch_min=${CLAUDE_STATUSLINE_FETCH_MIN:-20}
    if [ -n "$git_common_dir" ] && [ "$fetch_min" -gt 0 ] 2>/dev/null; then
      stamp="$git_common_dir/statusline-fetch.stamp"
      # Stamp before fetching so offline or failing fetches still wait a full interval
      if [ -z "$(find "$stamp" -mmin -"$fetch_min" 2>/dev/null)" ] && touch "$stamp" 2>/dev/null; then
        # BatchMode: a passphrase prompt would hang or draw over the terminal
        ssh_cmd=$(git config core.sshCommand || echo ssh)
        (GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="$ssh_cmd -o BatchMode=yes" \
          git fetch --quiet --no-tags --no-auto-maintenance </dev/null >/dev/null 2>&1 &)
      fi
    fi

    ahead=$(git --no-optional-locks rev-list --count @{upstream}..HEAD 2>/dev/null)
    behind=$(git --no-optional-locks rev-list --count HEAD..@{upstream} 2>/dev/null)
    [ "${ahead:-0}" -gt 0 ] && git_status_icons="${git_status_icons}↑${ahead}"
    [ "${behind:-0}" -gt 0 ] && git_status_icons="${git_status_icons}↓${behind}"
    # Lines the next pull brings in: upstream side since the merge base, binary files skipped
    if [ "${behind:-0}" -gt 0 ]; then
      read -r incoming_added incoming_removed < <(
        git --no-optional-locks diff --numstat "HEAD...@{upstream}" 2>/dev/null |
          awk '$1 != "-" { a += $1; d += $2 } END { print a + 0, d + 0 }'
      )
    fi
  fi
fi

# PR under review, recorded by hooks/review-pr-track.sh; hidden when it is the branch's own PR
lc() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
review_pr="" review_repo="" review_state="" review_repo_lc="" current_slug_lc=""
review_dir="${TMPDIR:-/tmp}/claude-review-pr"
# owner check: a shared /tmp folder created by another user must not feed the status line
if [[ "$session_id" =~ ^[A-Za-z0-9_-]+$ ]] && [ -O "$review_dir" ] && [ -f "$review_dir/$session_id" ]; then
  IFS=$'\t' read -r review_pr review_repo <"$review_dir/$session_id"
  [[ "$review_pr" =~ ^[0-9]+$ && "$review_repo" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || review_pr=""
fi
if [ -n "$review_pr" ]; then
  current_slug=""
  [[ "$pr_url" =~ /([^/]+/[^/]+)/pull/ ]] && current_slug=${BASH_REMATCH[1]}
  if [ -z "$current_slug" ]; then
    origin_url=$(git --no-optional-locks remote get-url origin 2>/dev/null)
    [[ "${origin_url%.git}" =~ [:/]([^/:]+/[^/:]+)$ ]] && current_slug=${BASH_REMATCH[1]}
  fi
  # GitHub owner and repo names are case-insensitive
  review_repo_lc=$(lc "$review_repo")
  current_slug_lc=$(lc "$current_slug")
  [ "$review_pr" = "$pr_number" ] && [ "$review_repo_lc" = "$current_slug_lc" ] && review_pr=""
fi
if [ -n "$review_pr" ]; then
  # one cache per PR: a fetch still running for the previous PR cannot overwrite this one
  review_cache="$review_dir/$session_id.${review_repo//\//_}.$review_pr.state"
  # refresh in the background at most once a minute (gh takes ~1s); the cache holds one GitHub state word
  if [ -z "$(find "$review_cache" -mmin -1 2>/dev/null)" ] && touch "$review_cache" 2>/dev/null; then
    # the record check keeps a fetch that outlives SessionEnd from leaving a cache file behind
    (gh pr view "$review_pr" -R "$review_repo" --json state,isDraft,reviewDecision \
      --jq 'if .state != "OPEN" then .state elif .isDraft then "DRAFT" else (.reviewDecision // "") end' \
      >"$review_cache.tmp" 2>/dev/null && [ -f "$review_dir/$session_id" ] && mv "$review_cache.tmp" "$review_cache"
    rm -f "$review_cache.tmp") </dev/null >/dev/null 2>&1 &
  fi
  review_state=$(cat "$review_cache" 2>/dev/null)
fi

# --- Output ---

dir_label="$dir_basename"
[ -n "$worktree_name" ] && dir_label="${repo_name:-$dir_basename}"
printf '\033[01;32m[\033[01;37m📁 %s\033[01;32m]\033[00m ' "$dir_label"

if [ -n "$project_basename" ]; then
  printf '\033[38;5;208m📂 %s\033[0m ' "$project_basename"
fi

# Worktree indicator (teal, before git branch); branch is shown in the git segment
if [ -n "$worktree_name" ]; then
  printf '\033[38;5;43m🌿%s\033[0m ' "$worktree_name"
fi

if [ -n "$git_branch" ]; then
  printf '\033[38;5;150m(%s' "$git_branch"
  if [ -n "$git_status_icons" ]; then
    printf '\033[38;5;214m%s' "$git_status_icons"
  fi
  [ "${incoming_added:-0}" -gt 0 ] && printf ' \033[38;5;78m+%s' "$incoming_added"
  [ "${incoming_removed:-0}" -gt 0 ] && printf ' \033[38;5;203m-%s' "$incoming_removed"
  printf '\033[38;5;150m)\033[0m '
fi

if [ -n "$git_worktree" ] && [ -z "$worktree_name" ]; then
  printf '\033[38;5;43m🌿%s\033[0m ' "$git_worktree"
fi

# Open PR for the branch, colored by review state
if [ -n "$pr_number" ]; then
  case "$pr_review_state" in
    approved)          pr_color=78;  pr_icon='✅' ;;
    changes_requested) pr_color=203; pr_icon='🔴' ;;
    draft)             pr_color=240; pr_icon='📝' ;;
    *)                 pr_color=214; pr_icon='⏳' ;;
  esac
  # OSC 8 makes the label a clickable link; the URL is checked so it cannot inject escapes
  pr_link_open="" pr_link_close=""
  if [[ "$pr_url" =~ ^https://[A-Za-z0-9./_-]+$ ]]; then
    pr_link_open="\033]8;;$pr_url\a" pr_link_close='\033]8;;\a'
  fi
  printf '\033[38;5;%sm%b%sPR#%s%b\033[0m ' "$pr_color" "$pr_link_open" "$pr_icon" "$pr_number" "$pr_link_close"
fi

# PR under review, colored by GitHub state; repo name shown when it is another repo
if [ -n "$review_pr" ]; then
  case "$review_state" in
    APPROVED)          review_color=78 ;;
    CHANGES_REQUESTED) review_color=203 ;;
    DRAFT | CLOSED)    review_color=240 ;;
    MERGED)            review_color=141 ;;
    *)                 review_color=214 ;;
  esac
  review_label="PR#$review_pr"
  if [ "$review_repo_lc" != "$current_slug_lc" ]; then
    # a fork and its upstream share the repo name: the owner tells them apart
    if [ "${review_repo_lc#*/}" = "${current_slug_lc#*/}" ]; then
      review_label="$review_repo#$review_pr"
    else
      review_label="${review_repo#*/}#$review_pr"
    fi
  fi
  # repo and number were validated when read, so the URL is safe inside OSC 8
  printf '\033[38;5;%sm\033]8;;https://github.com/%s/pull/%s\a👀%s\033]8;;\a\033[0m ' \
    "$review_color" "$review_repo" "$review_pr" "$review_label"
fi

# Session line churn
if [ -n "$lines_added" ] || [ -n "$lines_removed" ]; then
  if [ "${lines_added:-0}" -ne 0 ] 2>/dev/null || [ "${lines_removed:-0}" -ne 0 ] 2>/dev/null; then
    printf '\033[38;5;78m+%s\033[0m\033[38;5;203m-%s\033[0m ' "${lines_added:-0}" "${lines_removed:-0}"
  fi
fi

if [ -n "$version" ]; then
  printf '\033[38;5;240mv%s\033[0m ' "$version"
fi

# Agent name (orange, before model)
if [ -n "$agent_name" ]; then
  printf '\033[38;5;208m🤖%s\033[0m ' "$agent_name"
fi

printf '\033[38;5;147m%s\033[0m' "$model_name"

if [ -n "$effort_level" ]; then
  printf ' \033[38;5;221m⚡%s\033[0m' "$effort_level"
fi

if [ "$thinking_enabled" = "true" ]; then
  printf ' \033[38;5;177m🧠\033[0m'
fi

if [ -n "$input_tokens_fmt" ]; then
  printf ' \033[38;5;117m📥%s\033[0m' "$input_tokens_fmt"
fi
if [ -n "$output_tokens_fmt" ]; then
  printf ' \033[38;5;81m📤%s\033[0m' "$output_tokens_fmt"
fi

if [ -n "$ctx_size_fmt" ]; then
  printf ' \033[38;5;87m📊%s\033[0m' "$ctx_size_fmt"
fi

if [ -n "$context_used" ]; then
  ctx_used_int=$(printf '%.0f' "$context_used" 2>/dev/null || echo "$context_used")
  if [ "$ctx_used_int" -ge 80 ] 2>/dev/null; then
    printf ' \033[38;5;203m%d%%\033[0m' "$ctx_used_int"
  elif [ "$ctx_used_int" -ge 60 ] 2>/dev/null; then
    printf ' \033[38;5;215m%d%%\033[0m' "$ctx_used_int"
  else
    printf ' \033[38;5;158m%d%%\033[0m' "$ctx_used_int"
  fi
fi

# Rate limits (Claude.ai Pro/Max only) — show only when >=50%
# Format remaining time: <60min => Nmin, <24h => Nh, else Nd
fmt_remaining() {
  local resets_at=$1 now diff
  [ -z "$resets_at" ] && return
  now=$(date +%s)
  diff=$((resets_at - now))
  [ "$diff" -le 0 ] && return
  if [ "$diff" -lt 3600 ]; then
    printf '%dmin' $((diff / 60))
  elif [ "$diff" -lt 86400 ]; then
    printf '%dh' $((diff / 3600))
  else
    printf '%dd' $((diff / 86400))
  fi
}

show_5h=0
show_7d=0
[ -n "$rate_5h" ] && awk "BEGIN {exit !($rate_5h >= 50)}" && show_5h=1
[ -n "$rate_7d" ] && awk "BEGIN {exit !($rate_7d >= 50)}" && show_7d=1

if [ "$show_5h" = 1 ] || [ "$show_7d" = 1 ]; then
  printf ' \033[38;5;245m['
  if [ "$show_5h" = 1 ]; then
    awk "BEGIN {printf \"5h:%.0f%%\", $rate_5h}"
    rem=$(fmt_remaining "$rate_5h_resets")
    [ -n "$rem" ] && printf ' (%s)' "$rem"
  fi
  [ "$show_5h" = 1 ] && [ "$show_7d" = 1 ] && printf ' '
  if [ "$show_7d" = 1 ]; then
    awk "BEGIN {printf \"7d:%.0f%%\", $rate_7d}"
    rem=$(fmt_remaining "$rate_7d_resets")
    [ -n "$rem" ] && printf ' (%s)' "$rem"
  fi
  printf ']\033[0m'
fi

printf '\n'
