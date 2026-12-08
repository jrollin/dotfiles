#!/bin/sh
# dracula hardcodes one color for all window flags; draw the bell "!" in red bold so it stands out.
# Run after dracula loads (it resets window-status-format). Idempotent: the patched format no longer
# contains "#{window_flags}"; no-op when @dracula-show-flags is off.
fmt=$(tmux show -gwv window-status-format)
tmux set -gw window-status-format "$(printf '%s' "$fmt" |
  sed 's|#{window_flags}|#{s/!//:window_flags}#{?window_bell_flag,#[fg=#ff5555]#[bold]!,}|')"
