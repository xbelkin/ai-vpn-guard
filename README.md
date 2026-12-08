# ai-vpn-guard

A small macOS watchdog that keeps AI apps and AI websites from running without a VPN, so they never see your real IP.

It supports **Happ** (in TUN mode) and **VmVApp** out of the box. Any other VPN app that runs through `utun` can be added with one line in `VPN_TUNNELS`.

## What it does

| Situation | What happens |
|---|---|
| Gemini / ChatGPT / Claude / Perplexity app starts while the VPN is off | The app is **paused** (SIGSTOP) and Happ comes to the front. If the VPN comes up within 25 s, the app resumes. Otherwise it is closed. |
| The VPN drops while the app is running | Same: pause, wait, resume or close. |
| The VPN exits through a blocked country (`RU`, `BY`) | The app is closed. The exit country is checked through Cloudflare `cdn-cgi/trace` every 30 s. |
| The VPN is on, but traffic to gemini.google.com, chatgpt.com or claude.ai bypasses the tunnel (VPN exclusions or split tunneling) | The app is closed and a notification says which site is leaking. |
| The VPN is off and an AI website is open in Opera Neon, Opera, Chrome or Safari | Those tabs are closed. |

Every action shows a macOS notification and is written to `~/Library/Logs/ai-vpn-guard.log`.

## Install

```bash
./install.sh     # installs to ~/.local/bin and starts a LaunchAgent (runs at login)
./uninstall.sh   # removes everything
```

The first time the guard closes a tab, macOS asks whether `bash` may control the browser. Click **Allow**. You can change this later in System Settings → Privacy & Security → Automation.

## Settings

The settings are at the top of `ai-vpn-guard.sh`:

- `VPN_TUNNELS`: the supported VPN apps, one `"App name|path to tunnel process"` per line. To find the tunnel process of another app, run `ps -axo command | grep -i appex` while it is connected;
- `APPS`: a regular expression matching the paths of the apps to guard;
- `SITES`: the domains whose tabs get closed;
- `BROWSERS`: the browsers to check;
- `BAD_COUNTRIES`: the forbidden exit countries;
- `WAIT_VPN`: how many seconds to wait for the VPN.

After editing, run `./install.sh` again.

**Temporary pause:** `touch ~/.ai-vpn-guard-pause`. To resume: `rm ~/.ai-vpn-guard-pause`.

## Load

When no guarded app is running, the guard runs one `pgrep` every 0.5 s. Every 2 s it also checks the route table. That comes to roughly 0.1% of one CPU core and about 2 MB of memory.

## Limitations

- Happ and VmVApp have no official "connect" command, so the guard opens the VPN app and you press Connect yourself.
- The leak check sees exclusions made through the system route table. If a VPN sends some sites directly from inside its own core, the route still shows the tunnel; for that case there is the exit-country check.
- The app is paused only after it has started, within 0.5 s. That is usually earlier than its first network request, but not guaranteed.
- Browser tabs are closed only when the VPN is fully off. Website routing while the VPN is on is handled by the Happ routing profile.

## License

[MIT](LICENSE)
