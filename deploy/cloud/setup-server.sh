#!/usr/bin/env bash
# One-time setup of a fresh Ubuntu EC2 server. Run as the normal "ubuntu" user:
#   bash setup-server.sh
set -euo pipefail

echo "== 1. System updates"
sudo apt-get update -y && sudo apt-get upgrade -y

echo "== 2. Swap file (a 1 GB server needs it while building the .NET image)"
if ! swapon --show | grep -q /swapfile; then
  sudo fallocate -l 2G /swapfile
  sudo chmod 600 /swapfile
  sudo mkswap /swapfile
  sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab >/dev/null
fi

echo "== 3. Docker (official install script: read it first if you like, https://get.docker.com)"
if ! command -v docker >/dev/null; then
  curl -fsSL https://get.docker.com -o /tmp/get-docker.sh
  sudo sh /tmp/get-docker.sh
  sudo usermod -aG docker "$USER"
fi

echo "== 4. Firewall on the server itself (the AWS security group is the first layer, this is the second)"
sudo ufw allow OpenSSH
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw --force enable

echo
echo "Done. Log out and back in once so the docker group applies, then continue with deploy/cloud/README.md step 5."
