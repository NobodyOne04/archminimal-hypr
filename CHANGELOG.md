# Changelog

## Unreleased

### Fixed
- The root-owned checkout guard no longer lets through a makefile from outside the checkout whose path has a space (`make -f`)
- Security review: turning the camera on asks for your password (off stays one key), and an unreadable camera state never switches it on; a mic toggle before the inputs are ready is no longer undone, and switching the mic on leaves inputs muted elsewhere alone; the mic key no longer works while locked; a typed but unsent lock-screen password is cleared after a minute, on Escape and when locking again; log out, reboot and shut down only from the power menu and on a second Enter, and an unmatched power-menu search runs nothing; clipboard text no longer goes into command lines, and the list is dropped when the launcher closes; each bar shows the window title and active workspace of its own monitor only; external text (titles, network and device names, notification labels, clipboard) is shown as plain text, never markup
- The bar's Wi-Fi button opens the frontend of the Wi-Fi service that runs (`nmtui` for NetworkManager, `impala` for iwd, which `make deps` now installs) and says what to enable when neither runs, instead of a terminal that closes at once (Codex audit)
- Security: the mic switch re-mutes a live input even while another input is still starting; the lock screen gives the password only to a hidden PAM prompt and fails on any other (Codex audit)

### Added
- Supervised, confirmed lock (ADR-0013): the shell and hypridle start again if they die, a lock counts only once every screen is covered (hyprlock if the shell can't), suspend never runs before it, and a shell restarted while locked takes the lock back
- Mic and camera kill switches (`Super + Shift + M` / `C`): mutes every mic; turns the camera hard off by unloading and blocking its driver (`make privacy`, sudo, once)
- Notification center (`Super + Alt + N`, `ntf` in the bar): this session's notifications, act on them, clear one or all; do not disturb now keeps them there instead of dropping them
- Arch-logo cursor in the archminimal cyan (hyprcursor theme, `make cursor`)
- Decision records in `docs/adr/`: ten ADRs for the repo's existing decisions
- CI runs `make lint` (Hyprland `--verify-config`, qmllint, shellcheck, JSON) on every PR, in an Arch container
- `CLAUDE.md`: how to work on this repo with Claude Code

### Changed
- Every target run as root, and `make deps`, `services` and `privacy`, stop on a checkout anyone but root could change (archminimal-setup ADR-0013)
- Renamed `hyprland` → `archminimal-hypr` (on GitHub: history kept, old URLs redirect); README clone path
  and file tree follow
- Apache-2.0 license: LICENSE file, linked from the README

### Fixed
- Privacy keys: the camera key said "not installed" after `sudo make privacy` until the shell restarted; both keys now send a full notification ("Microphone off", "Camera off") instead of a short popup
- Links and comments point to the login screen's new repo, `archminimal-greeter` (was `sddm-login`)
- The lock screen no longer has reboot / shutdown buttons: anyone at the keyboard could throw away the
  unsaved work in the apps behind it, without the password
- README: clone path and repo name, links to the login screen repo (the greeter link pointed at a folder
  that doesn't exist), and the clipboard note (password managers' copies are already skipped by cliphist)
- `make lint` never ran qmllint on Arch (it lives in `/usr/lib/qt6/bin`, not on PATH); now it does
- Launcher power menu: Lock says "lock screen", not "hyprlock" (that's only the fallback)
