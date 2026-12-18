#!/usr/bin/env bash
# Deploys the bot on the server: installs dependencies and restarts the
# systemd service. Git sync is done by the CI workflow before this script
# runs, so deploy.sh always executes in its freshest version.
set -Eeuo pipefail

# Checkout is ${BASE_DIR}/${APP_NAME}; the unit is ${APP_NAME}.service.
APP_NAME="prime-bot"

_checkout="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE_DIR="${BASE_DIR:-${DIR_BASE:-$(dirname "${_checkout}")}}"
BASE_DIR="${BASE_DIR%/}"
APP_DIR="${BASE_DIR}/${APP_NAME}"
if [[ "${APP_DIR}" != "${_checkout}" ]]; then
  echo "Checkout is ${_checkout}, expected ${APP_DIR} (BASE_DIR/APP_NAME)" >&2
  exit 1
fi

SERVICE="${APP_NAME}.service"

as_root() {
  if [[ "$(id -u)" -eq 0 ]]; then
    "$@"
  else
    sudo -n "$@"
  fi
}

cd "${APP_DIR}"

# Secrets live only on the server, outside git.
if [[ ! -s .env ]]; then
  echo "ERROR: .env is missing or empty — create it on the server first."
  exit 1
fi
grep -q "^BOT_TOKEN=" .env || { echo "ERROR: BOT_TOKEN is missing in .env"; exit 1; }

# Recreate the venv if it was copied from another path or its Python is gone.
# ([[ -d .venv ]] is not enough: pip's shebang then points at a missing interpreter.)
if [[ ! -x .venv/bin/python3 ]]; then
  rm -rf .venv
  python3 -m venv .venv
fi
.venv/bin/python3 -m pip install -q -r requirements.txt

as_root install -m 644 "${SERVICE}" "/etc/systemd/system/${SERVICE}"
as_root systemctl daemon-reload
as_root systemctl enable "${SERVICE}"
as_root systemctl restart "${SERVICE}"
sleep 2
as_root systemctl --no-pager --lines=40 status "${SERVICE}" || true
as_root systemctl is-active --quiet "${SERVICE}"
echo "Deployed: $(git rev-parse --short HEAD)"
