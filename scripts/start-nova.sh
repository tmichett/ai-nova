#!/bin/bash
# Start Nova on this Mac. Does not rebuild the UI or rewrite nova.toml.
# Ollama is optional: a Claude brain does not need it. See docs/macos.md.
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
CHECK_ONLY=0
export PATH="${HOME}/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:${PATH:-}"

usage() {
  cat <<EOF
Usage: start-nova.sh [options]

Try to start a Podman container named ollama when it is down, then Nova's LaunchAgents. Ollama is optional.

Options:
  --check-only   Report status only; do not start anything
  -h, --help     Show this help

Page:  http://127.0.0.1:4700
Full check: ${repo}/scripts/health-check-nova.sh
Setup: ${repo}/docs/macos.md
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --check-only) CHECK_ONLY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

nova_up() { curl -fsS --max-time 3 http://127.0.0.1:4700/api/health >/dev/null 2>&1; }
ollama_up() { curl -fsS --max-time 3 http://127.0.0.1:11434/api/tags >/dev/null 2>&1; }

agent_print() { launchctl print "gui/$(id -u)/$1" 2>/dev/null; }
agent_loaded() { agent_print "$1" >/dev/null 2>&1; }
agent_running() { agent_print "$1" | grep -q 'state = running'; }

report() {
  local rc=0
  if ollama_up; then echo "OK   Ollama http://127.0.0.1:11434"
  else echo "DOWN Ollama http://127.0.0.1:11434"; rc=1; fi
  for label in com.nova.serve com.nova.runner; do
    if agent_running "$label"; then echo "OK   LaunchAgent $label"
    elif agent_loaded "$label"; then echo "DOWN LaunchAgent $label (loaded, not running)"; rc=1
    else echo "DOWN LaunchAgent $label (not loaded)"; rc=1; fi
  done
  if nova_up; then echo "OK   Nova http://127.0.0.1:4700/api/health"
  else echo "DOWN Nova http://127.0.0.1:4700/api/health"; rc=1; fi
  return "$rc"
}

if [ "$CHECK_ONLY" -eq 1 ]; then
  report
  exit $?
fi

if ! ollama_up; then
  if command -v podman >/dev/null 2>&1; then
    echo "Ollama is down. Trying: podman start ollama"
    if podman start ollama; then
      i=0
      while [ "$i" -lt 30 ]; do
        if ollama_up; then break; fi
        i=$((i + 1))
        sleep 1
      done
    fi
  fi
  if ! ollama_up; then
    echo "Ollama is not answering on :11434. Continuing. A local brain needs it. See ${repo}/docs/macos.md" >&2
  fi
fi

if [ ! -f "$HOME/.config/nova/nova.toml" ]; then
  echo "No ~/.config/nova/nova.toml. Nova uses built-in defaults until you add one. See ${repo}/docs/macos.md" >&2
fi

if ! agent_loaded com.nova.serve || ! agent_loaded com.nova.runner; then
  "$repo/scripts/install-nova-launchagents.sh"
else
  for label in com.nova.serve com.nova.runner; do
    if ! agent_running "$label"; then
      echo "Starting $label..."
      launchctl kickstart -k "gui/$(id -u)/$label"
    fi
  done
fi

wait_for_nova() {
  i=0
  while [ "$i" -lt 40 ]; do
    if nova_up; then
      return 0
    fi
    i=$((i + 1))
    sleep 1
  done
  return 1
}

if wait_for_nova; then
  echo "Nova is up at http://127.0.0.1:4700"
  exit 0
fi

echo "Nova is not answering yet. Restarting com.nova.serve..."
launchctl kickstart -k "gui/$(id -u)/com.nova.serve"
if wait_for_nova; then
  echo "Nova is up at http://127.0.0.1:4700"
  exit 0
fi
echo "Nova did not answer at http://127.0.0.1:4700. See ~/Library/Logs/nova-serve.log" >&2
exit 1
