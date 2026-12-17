# macOS

NOVA's page and runner can start at login on a Mac through two LaunchAgents. Linux and WSL keep using `scripts/install.sh` and systemd. This page is the Mac path: configure the machine, then install the launch scripts.

The notes page does not need Ollama, an EnMaas key, opencode, or the Cursor `agent` command. Anything that needs one of those stays unavailable until you add it. The runner still starts.

## What you need

- macOS
- `git`, [uv](https://docs.astral.sh/uv/), and Node.js with `npm`
- On Apple silicon, Python 3.13 has to be the arm64 build. An x86_64 CPython 3.13 matches `.python-version` and cannot install the arm64 wheels:

```bash
uv python install cpython-3.13-macos-aarch64
```

On an Intel Mac, `uv python install 3.13` is enough when 3.13 is not already there.

## Install the program

```bash
git clone https://github.com/Arthus1/ai-nova.git nova
cd nova
uv sync
npm --prefix ui install && npm --prefix ui run build
```

## Configure

Settings live in `~/.config/nova/nova.toml`. Every key is optional; the comments in the example are the defaults.

```bash
mkdir -p ~/.config/nova
cp config/nova.example.toml ~/.config/nova/nova.toml
```

Edit that file:

- `[vault] dir` is the Obsidian vault (or any folder of Markdown notes). Without it, no notes are indexed. `include` is the folder inside that vault that the AI Brain search uses, `AI Brain` by default. `whole = true` also indexes the rest of the vault. Saving **Whole vault** in the page writes that key.
- `[chat] scope` is where a new visit starts: `brain` or `vault`.
- `[brain] boot` is the model the page starts on, `ollama:<name>` or `claude:<model>`. Use a model you have. Switching in the page lasts until the next restart.
- `[runs]` points coding runs at opencode and Cursor when you want them. Leave the lines commented until those tools are installed.

Do not put API keys in `nova.toml`. A key belongs in the environment:

- `ENMAAS_API_KEY` in the environment of the LaunchAgent, or in a file named by `NOVA_ENV_FILE` (default `~/.cursor/agentic-os.env`), or in `~/enmaas_key` when that file is mode `600`.
- A key file that exists and is not mode `600` is refused. The runner logs that and does not read it.
- With no key, the runner still starts. Runs that call EnMaas stay unavailable.
- `opencode` and `agent` missing from `PATH` is the same: the runner logs it and keeps going. `uv` is required.

LaunchAgents do not inherit your shell `PATH`. The wrapper adds `~/.local/bin`, Homebrew (`/opt/homebrew/bin` on Apple silicon, `/usr/local/bin` on Intel), and the system directories. If `uv` or a coding CLI lives somewhere else, such as MacPorts (`/opt/local/bin`) or a version manager, set `NOVA_LAUNCH_PATH` in both plists under `EnvironmentVariables` to the full `PATH` those agents should use. When that variable is set, it replaces the built-in list. `scripts/start-nova.sh` and `scripts/health-check-nova.sh` are run from your terminal, so they keep your shell `PATH` and also look in those Homebrew directories.

NOVA's own data (the index, the token, conversations) is under `~/.local/share/nova/`. The default workspace is created on first start.

Ollama, if you want a local brain: install it from [ollama.com](https://ollama.com) or Homebrew, run `ollama pull <model>`, and set `[brain] boot` to `ollama:<model>`. It listens on `http://127.0.0.1:11434`. A Claude brain uses the Claude Code login and does not need Ollama.

## Launch scripts

| Script | What it does |
| --- | --- |
| `scripts/install-nova-launchagents.sh` | Writes `~/Library/LaunchAgents/com.nova.serve.plist` and `com.nova.runner.plist`, then loads them. `--uninstall` unloads and deletes the plists. Exits 2 on anything other than macOS. |
| `scripts/nova-launchd-wrapper.sh` | What the plists run. `serve` starts the page. `runner` starts the coding runner. |
| `scripts/start-nova.sh` | If Ollama is down and `podman` can start a container named `ollama`, it tries that, then loads the LaunchAgents when they are missing and kicks a stopped one. It does not rebuild the UI or rewrite `nova.toml`. `--check-only` only prints status. |
| `scripts/health-check-nova.sh` | Read-only check. `--quick` skips the model list and runner detail. `--heal` tries `podman start ollama` and loads any missing LaunchAgent, then checks once more. |

Logs: `~/Library/Logs/nova-serve.log` and `~/Library/Logs/nova-runner.log`.

Install and start:

```bash
scripts/install-nova-launchagents.sh
scripts/start-nova.sh
```

The page is http://127.0.0.1:4700.

Restart one agent:

```bash
launchctl kickstart -k "gui/$(id -u)/com.nova.serve"
launchctl kickstart -k "gui/$(id -u)/com.nova.runner"
```

Remove them:

```bash
scripts/install-nova-launchagents.sh --uninstall
```

Check:

```bash
scripts/health-check-nova.sh
```

A missing notes page, a missing UI build, a secret written into `nova.toml`, or a key file that is not mode `600` is a failure. Ollama down, no EnMaas key, no `opencode`, no `agent`, and no dashboard are warnings. The Overview's system section reads memory, uptime, and disk without `/proc`, so that page answers on a Mac. LaunchAgent status stays in this health check; systemd is the Linux service report.
