---
name: artifact
description: >
  Host/publish any local static HTML page or static folder via free anomalyco
  OpenTunnel (opentunnel.xyz) — no payment, no deploy hosting. Use when user
  says "artifact", "захости", "хости страничку", "опубликуй локальную
  страницу", "покажи по ссылке", host/preview/share a local HTML page or
  static site via opentunnel, or make-and-host a one-file HTML page.
---

# Artifact

Serve a local static page/folder on localhost, expose it via OpenTunnel
(anomalyco, opentunnel.xyz, free), verify it publicly, report the URL.
Link lives only while PC on + server + tunnel running.

## Workflow

1. Page

- User asks to create a page: write `index.html` in project/working dir.
  Do not overwrite unrelated files.
- Page exists: serve its folder; entry point must be `index.html`.
- Static only preferred. For dynamic apps use their own dev server
  (e.g. `bun dev`, `npm run dev`, `vite`) instead of `python http.server`.
- Assets must be relative/local paths; absolute/`localhost` URLs break
  under the tunnel.

2. Port

- Default: `8765`.
- Check free first:

  ```sh
  ss -ltnp | grep ':8765 ' || curl -fsS http://127.0.0.1:8765/ >/dev/null && echo busy
  ```

- Occupied: pick another free port. Never kill someone else's process
  to free it.
- Reuse already-running server only if it serves same directory.

3. Local server (detached)

```sh
nohup python3 -m http.server <port> --directory <dir> \
  >/tmp/opentunnel-artifact-server.log 2>&1 &
echo $!   # record PID
```

- Use per-artifact log/PID names for multiple artifacts, e.g.
  `/tmp/opentunnel-artifact-<name>-server.log`.
- `nohup ... &` so server survives agent session.

4. Install CLI if missing

```sh
command -v opentunnel || curl -fsSL https://opentunnel.xyz/install | sh
```

- Binary lands in `~/.local/bin/opentunnel`. Retry once on transient failure.
- Alternatives: `brew install anomalyco/tap/opentunnel`,
  `npm install -g opentunnel`, `cargo install opentunnel-cli`.

5. Route

```sh
opentunnel route add <port>
# prints: https://<route>.<id>.opentunnel.xyz  (capture it)
```

- Prefer default random 16-char route (unguessable).
  `--name <name>` only when user wants readable name.
- `route add` daemonizes (`opentunnel serve` keeps running); keep both
  processes `nohup`/background so they survive agent session. Record PIDs:

  ```sh
  pgrep -af opentunnel
  ```

6. Verify (mandatory, don't just claim)

```sh
opentunnel status
curl -fsS http://127.0.0.1:<port>/
curl -fsS <public_url>
pgrep -af 'http.server|opentunnel'
```

- `opentunnel status` shows connected.
- Public `curl` returns 200 and body contains expected title/marker.
- Local `curl` returns 200. Both PIDs alive.

7. Report to user

- Public URL first.
- Then: file/dir served, port, server + tunnel PIDs, log paths
  (`/tmp/opentunnel-artifact-*.log`), restart commands.
- Caveat, explicit: free/no payment, but live ONLY while PC on +
  local server + tunnel running; reboot/sleep/kill => link dead
  until restarted.
- Stop: `kill <server_pid> <tunnel_pid>` (recorded PIDs only).

Example report:

```
https://abc123xyz.opentunnel.xyz
dir: /path/to/page (index.html), port 8765
server PID 12345, tunnel PID 12346
logs: /tmp/opentunnel-artifact-server.log
restart: nohup python3 -m http.server 8765 --directory /path/to/page >/tmp/opentunnel-artifact-server.log 2>&1 & ; opentunnel route add 8765
stop: kill 12345 12346
live only while PC on + server + tunnel running
```

8. Multiple artifacts

- Separate port + route/log/PID set per page.
- Never point two routes at servers serving different dirs confusedly;
  one route per server/port/dir.

9. Traps

- opentunnel.xyz (anomalyco, this skill) is NOT opentunnel.net
  (different service, $1/mo premium). Never confuse, never bill.
- Port in use: pick another port, don't kill strangers' processes.
- Route name collision: retry with another/random name.
- Absolute asset URLs break under tunnel — keep assets relative.
- Sharing URL gives anyone with it access. It is not authentication.
  Warn before exposing anything sensitive/local-only.
