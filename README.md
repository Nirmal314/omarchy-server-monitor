# Server Monitor

An Omarchy bar widget for monitoring one Linux server over SSH. The bar shows SSH status and uses the theme's danger color when CPU usage exceeds 90%. Open the panel for CPU and RAM history, root storage usage, and uptime.

## Install

Requires Omarchy 4.5 or newer, Bash, and OpenSSH on the desktop. The Linux server needs a shell, `awk`, `df`, `head`, `sleep`, `uname`, and readable `/proc` metrics.

Copy the HTTPS clone URL from this private repository. On the Omarchy machine, authenticate GitHub CLI with an account that has access, then configure Git to use its credentials.

```sh
gh auth login --hostname github.com --git-protocol https
gh auth setup-git --hostname github.com
omarchy plugin add 'HTTPS_CLONE_URL' --enable
```

An SSH clone URL also works with a GitHub SSH key that can authenticate without a prompt. GitHub repository access and the monitored server's SSH access are separate.

## Configure

Open the widget, enter the server's `user@host` and port, and save. The default port is 22. The server must be reachable from the desktop, have a trusted host key, and accept an SSH key available to the desktop session. Verify the host fingerprint in an interactive SSH session before accepting it.

Use **I** to change the refresh interval from its default of 60 seconds. **F5** refreshes, **P** pauses or resumes checks, **O** opens SSH, and **E** edits the connection. **Tab** moves between controls and **Esc** backs out.

The widget stores its server settings in Omarchy's local bar configuration. Background checks run read-only commands over SSH. History stays in memory.

## Update or remove

```sh
omarchy plugin update archer-nemo.server-monitor
omarchy plugin remove archer-nemo.server-monitor
```
