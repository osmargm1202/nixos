# agent-push

ntfy server on lenovo (`https://ntfy.or-gm.com`, Tailscale only, `auth-default-access: deny-all`).

- **One topic per machine.** `agent-push` publishes to the topic named in
  `~/.config/agent-push/source` (default: short hostname), e.g. `lenovo`, `macbook13`.
- **Writers** (`lenovo`, `orgm`, `osmar`, `slci`): write-only on `*`. Credentials live in
  `~/.config/agent-push/netrc` (never committed).
- **Owner** (`mobile`, `osmarg`): read-only on `*`; subscribe each topic in the phone app.
- **Collaborators**: `./share-topic <topic> <user>` on lenovo gives read-only access to a
  single topic. Revoke with `ntfy access --reset <user>`.
- New machine: `./install-client [name]` (needs the local `netrc`), then subscribe its topic on the phone.
- The legacy topic `codex` is still readable/writable; nothing publishes there any more.
