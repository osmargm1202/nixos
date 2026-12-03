# GDM 50 saves the selected name but can retain the previous desktop's protocol.
# An empty protocol lets GDM resolve the saved name using its session files.
if [ "${GDMSESSION:-}" = i3 ] && [ "${XDG_SESSION_TYPE:-}" = x11 ]; then
  busctl --system --timeout=2s --allow-interactive-authorization=no call \
    org.freedesktop.Accounts "/org/freedesktop/Accounts/User$(id -u)" \
    org.freedesktop.Accounts.User SetSessionType s "" >/dev/null || true
fi
