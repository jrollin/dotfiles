#!/bin/bash
# Claude Code Notification hook: desktop alert naming the tmux session:window that needs attention
msg=$(jq -r '.message // empty' 2>/dev/null)
msg=${msg:-Claude Code needs your attention}
where=""
if [ -n "$TMUX_PANE" ]; then
  # auto-renamed windows carry the claude version, so show the name only when set by hand;
  # pane_id guard: tmux prints ":" with exit 0 for a pane that no longer exists
  where=$(tmux display-message -p -t "$TMUX_PANE" '#{?pane_id,#S:#I#{?automatic-rename,, #W},}' 2>/dev/null)
  # bell flags the window "!" in the status bar and choose-tree until it is visited
  tty=$(tmux display-message -p -t "$TMUX_PANE" '#{?pane_id,#{pane_tty},}' 2>/dev/null)
  [ -w "$tty" ] && printf '\a' >"$tty"
fi
title="Claude Code${where:+ $where}"

if [ "$(uname -s)" = "Darwin" ] && command -v terminal-notifier >/dev/null; then
  # click focuses Ghostty and switches tmux to the pane that asked;
  # pane id is validated because -execute runs through a shell
  args=(-title "$title" -message "$msg" -activate com.mitchellh.ghostty)
  if [[ "$TMUX_PANE" =~ ^%[0-9]+$ ]]; then
    args+=(-execute "$(command -v tmux) switch-client -t $TMUX_PANE")
  fi
  terminal-notifier "${args[@]}"
elif [ "$(uname -s)" = "Darwin" ]; then
  # argv keeps quotes in the message from breaking the AppleScript
  osascript -e 'on run argv' \
    -e 'display notification (item 2 of argv) with title (item 1 of argv)' \
    -e 'end run' "$title" "$msg"
elif command -v notify-send >/dev/null; then
  notify-send -a "Claude Code" -- "$title" "$msg"
elif [ -n "$TMUX_PANE" ]; then
  tmux display-message -t "$TMUX_PANE" "$title: $msg" 2>/dev/null
fi
# a missing desktop session must not surface as a hook error
exit 0
