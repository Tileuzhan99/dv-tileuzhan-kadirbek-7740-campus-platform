#!/usr/bin/env bash
# Installs the GitHub Actions self-hosted runner on the k3s server (run as ubuntu).
# The runner gets AWS access from the instance role and kubectl from ~/.kube/config.
#
# Usage: ops/install-runner.sh REGISTRATION_TOKEN
#   token: GitHub -> repo Settings -> Actions -> Runners -> New self-hosted runner
#   (valid 1 hour; it is not stored anywhere).
# Exit codes: 0 ok, 1 install error, 2 usage error
set -euo pipefail

[[ $# -eq 1 && "$1" != -* ]] || { sed -n '2,8p' "$0"; exit 2; }
TOKEN="$1"
VERSION="2.339.1"
REPO_URL="https://github.com/Tileuzhan99/dv-tileuzhan-kadirbek-7740-campus-platform"
DIR="$HOME/actions-runner"

mkdir -p "$DIR" && cd "$DIR"
if [[ ! -x ./config.sh ]]; then
  curl -fsSL -o runner.tgz "https://github.com/actions/runner/releases/download/v${VERSION}/actions-runner-linux-x64-${VERSION}.tar.gz"
  tar xzf runner.tgz && rm runner.tgz
fi
./config.sh --unattended --replace --url "$REPO_URL" --token "$TOKEN" \
  --name dv-tileuzhan-kadirbek-7740-k3s --labels k3s --work _work
sudo ./svc.sh install ubuntu
sudo ./svc.sh start
echo "runner installed: $(sudo ./svc.sh status | grep -m1 -o 'active (running)')"
