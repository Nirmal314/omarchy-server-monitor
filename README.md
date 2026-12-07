# Server Monitor for Omarchy

See whether a Linux server is reachable over SSH from the top bar. Open the panel for CPU and RAM history, root filesystem capacity, and uptime.

| | |
| --- | --- |
| Plugin ID | `archer-nemo.server-monitor` |
| Install path | `~/.config/omarchy/plugins/archer-nemo.server-monitor/` |
| Target | Omarchy 4.5+ and a Linux server with SSH access |

![Server Monitor details panel showing SSH status, CPU and RAM history, and root storage for a demo server](preview.png)

## Install

Install directly from GitHub on your Omarchy machine.

```sh
omarchy plugin add https://github.com/Nirmal314/omarchy-server-monitor.git --enable
```

## Connect to a server

Click the server icon in the right section of the bar, enter `user@host` and the port (22 by default), then save. The server must accept a key available to Omarchy’s desktop session. On first connection, use an interactive SSH session to verify and accept the host key.

### Set up SSH key access

Run these commands on the Omarchy machine. Use an existing SSH key if one is already set up. Otherwise, create an Ed25519 key with `ssh-keygen -t ed25519` and accept the default path if it is unused.

Copy the **public** key to the server account. Replace `user@host` and `22` with your destination and port, and adjust the key path if you use a different key.

```sh
ssh-copy-id -i ~/.ssh/id_ed25519.pub -p 22 user@host
```

Verify the server's host-key fingerprint if prompted, then authenticate with the server account's password or another allowed method. If the server only accepts preinstalled keys, have its administrator add the public key to that account's `~/.ssh/authorized_keys`.

Test the same kind of login the widget uses.

```sh
ssh -o BatchMode=yes -o StrictHostKeyChecking=yes \
  -o PreferredAuthentications=publickey -p 22 user@host true
```

A successful check exits without asking for input. For a passphrase-protected key, run `ssh-add ~/.ssh/id_ed25519` with the SSH agent available to your desktop session.

## Bar and details panel

| Indicator | Meaning |
| --- | --- |
| Gray dot | No completed SSH check yet |
| Green dot | Last SSH check succeeded |
| Red dot | Last SSH check failed |
| Danger-colored server icon | Latest CPU reading exceeded 90% |

The details panel shows the server's hostname, up to 30 minutes of CPU and RAM samples, and used, total, and available space for the filesystem mounted at `/`.

| Key in the panel | Action |
| --- | --- |
| **F5** | Refresh now |
| **P** | Pause or resume automatic checks |
| **O** | Open an interactive SSH terminal |
| **E** | Edit the SSH connection |
| **I** | Set the refresh interval (15–3,600 seconds, default 60) |
| **Tab** / **Shift+Tab** | Move between controls |
| **Esc** | Cancel editing or close the panel |

## Probe behavior

- Background checks use SSH keys and require a trusted host key. They disable SSH agent, X11, and port forwarding. The explicit **Open SSH** action uses your normal SSH configuration.
- Each widget instance allows a single active probe and spaces probe starts at least three seconds apart, including manual refreshes. Automatic checks run at the selected interval and can be paused.
- The SSH connection gets five seconds to establish. The local SSH process has a ten-second deadline, with one additional second for forced cleanup. The widget reads at most 512 bytes per check.
- The server runs a fixed, read-only command sequence without sudo. CPU measurement reads `/proc/stat` twice with a one-second sleep in between. The root filesystem query has its own two-second deadline and a one-second forced cleanup window. If a compatible server-side `timeout` is unavailable or the disk query fails, storage shows as unavailable and other metrics still work.
- The desktop needs Bash, OpenSSH, and GNU coreutils. The server needs a POSIX shell, standard Unix tools, and readable Linux `/proc` metrics. A `timeout` command that supports `-k` is also required for storage readings. History stays in memory, and the SSH destination is saved in Omarchy’s local bar settings.

## Update or remove

```sh
omarchy plugin update archer-nemo.server-monitor
omarchy plugin remove archer-nemo.server-monitor
```

## Validate a local checkout

Run these from the repository root. The probe tests use a local SSH stub and require no server access.

```sh
omarchy plugin validate .
bash tests/probe.sh
```
