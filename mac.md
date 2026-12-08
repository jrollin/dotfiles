# macOS Notes

## Keyboard — French AZERTY on external keyboard (Keychron Q2 65%)

macOS has no `Alt Gr` key. The standard "French" input source does not map `@` correctly with external keyboards.

Use the **"French - Numerical"** input source (System Settings → Keyboard → Input Sources).

The Keychron Q2 is a 65% layout — no key where `@` and `#` physically live on a full AZERTY board. Use Karabiner mappings instead:

- `Shift + Esc` → `#`
- `Cmd + Shift + Esc` → `@`

These use `osascript keystroke` to send the literal character regardless of active layout.

## utils

shottr (screnshot )

## Claude Code notifications

The `claude/.claude/hooks/notify-tmux.sh` Notification hook alerts when Claude Code needs attention.
The title names the tmux `session:window`; clicking focuses Ghostty and switches tmux to that pane.
It also rings the pane's bell, so tmux flags the window `!` (red in the dracula status bar, see
`tmux/.config/tmux/dracula-bell.sh`) and in `prefix s` / `prefix w` until the window is visited;
the session row lists the flagged window indexes (`! 2 3`).

- Install `terminal-notifier` (in `brew.txt`); without it the hook falls back to `osascript`,
  whose alerts open Script Editor on click
- Register it once with macOS: `open "$(brew --prefix terminal-notifier)/terminal-notifier.app"`
  (run from the CLI only, the Homebrew app fails with
  `Notifications are not allowed for this application`)
- System Settings → Notifications → **terminal-notifier**: allow, style **Banners**
- System Settings → Notifications → **Ghostty**: off, otherwise Claude Code's own terminal
  alert (passed through tmux by `allow-passthrough`) duplicates every notification
- Troubleshoot with `terminal-notifier -diagnose`
