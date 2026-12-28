# Shared by the Nix package and the portable launcher, which set plugin paths.
umask 077
tmux_cmd() { tmux -u "$@"; }

# One session, one group: every session folds into `main`, so a restore, a stray `tmux new`
# or an old Codeman outer session never leaves a second group behind. `main` is the session
# that already has that name, else the one with the most windows (the one worth keeping).
merge_sessions() {
  local id name win best client
  tmux_cmd list-sessions >/dev/null 2>&1 || return 0
  if ! tmux_cmd has-session -t =main 2>/dev/null; then
    best=$(tmux_cmd list-sessions -F '#{session_windows} #{session_id} #{session_name}' |
      { grep -v -e ' __orgm_restore__$' -e ' cm-' || true; } | sort -rn | awk 'NR == 1 { print $2 }')
    [[ -n $best ]] || return 0
    tmux_cmd rename-session -t "$best" main
  fi
  while read -r id name; do
    # cm-* are the per-tab views codeman-mirror makes of chosen windows (a tmux session group);
    # they own no windows of their own and vanish with their web tab.
    [[ $name == main || $name == __orgm_restore__ || $name == cm-* ]] && continue
    # Clients on the folded session follow its windows instead of being dropped.
    while read -r client; do
      [[ -n $client ]] && tmux_cmd switch-client -c "$client" -t =main 2>/dev/null || true
    done < <(tmux_cmd list-clients -t "$id" -F '#{client_name}' 2>/dev/null || true)
    while read -r win; do
      [[ -n $win ]] && tmux_cmd move-window -d -s "$win" -t =main: 2>/dev/null || true
    done < <(tmux_cmd list-windows -t "$id" -F '#{window_id}' 2>/dev/null || true)
    # The session ends when its last window moves out; this only catches an empty leftover.
    tmux_cmd kill-session -t "$id" 2>/dev/null || true
  done < <(tmux_cmd list-sessions -F '#{session_id} #{session_name}')
}
case "${1:-}" in
  plugins)
    "$RESURRECT/resurrect.tmux"
    tmux_cmd set-option -g @resurrect-save-script-path "$SAVE_PROXY"
    read -ra save_keys <<< "$(tmux_cmd show-option -gqv @resurrect-save)"
    if (( ${#save_keys[@]} == 0 )); then save_keys=(C-s); fi
    for key in "${save_keys[@]}"; do
      tmux_cmd bind-key "$key" run-shell "$SAVE_PROXY"
    done
    "$CONTINUUM/continuum.tmux"
    ;;
  start)
    # A rebuild or repeated start must leave an existing server alone.
    if existing=$(tmux_cmd list-sessions -F '#S' 2>/dev/null); then
      [[ $existing == __orgm_restore__ ]] || exit 0
    else
      tmux_cmd -f /dev/null new-session -d -s __orgm_restore__ -c "$HOME"
    fi
    # Load the real config only after marking this as a managed restore.
    # persistence.conf disables continuum's competing asynchronous restore.
    tmux_cmd set-option -g @orgm-managed-restore on
    tmux_cmd source-file "$HOME/.tmux.conf"
    # run-shell in the config is queued; a following client waits for it.
    tmux_cmd show-option -gqv @resurrect-restore-script-path >/dev/null
    if [[ -z $(tmux_cmd show-option -gqv @resurrect-restore-script-path) ]]; then
      echo 'tmux-session: resurrect plugin did not load' >&2
      exit 1
    fi
    export TMUX
    TMUX=$(tmux_cmd display-message -p '#{socket_path},#{pid},0')
    "$RESURRECT/scripts/restore.sh"
    # Keep a usable shell on the first boot without a snapshot.
    if (( $(tmux_cmd list-sessions -F '#S' | wc -l) > 1 )); then
      tmux_cmd kill-session -t =__orgm_restore__
    else
      tmux_cmd rename-session -t =__orgm_restore__ main
    fi
    # A snapshot taken with several sessions still comes back as one.
    merge_sessions
    ;;
  merge)
    merge_sessions
    ;;
  attach)
    # The one way in: fold stray sessions into `main`, then attach to it (creating it if absent).
    merge_sessions
    if [[ -n ${TMUX:-} ]]; then
      tmux_cmd has-session -t =main 2>/dev/null || tmux_cmd new-session -d -s main
      exec tmux -u switch-client -t =main
    fi
    exec tmux -u new-session -A -s main
    ;;
  save)
    tmux_cmd list-sessions >/dev/null 2>&1 || exit 0
    # Do not let timer/manual/shutdown saves collide at the same timestamp.
    exec 9>"${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/orgm-tmux-save.lock"
    flock -w 20 9
    export TMUX
    TMUX=$(tmux_cmd display-message -p '#{socket_path},#{pid},0')
    "$RESURRECT/scripts/save.sh" quiet
    ;;
  *) echo 'Usage: tmux-session {start|save|plugins|merge|attach}' >&2; exit 2 ;;
esac
