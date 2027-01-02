#!/usr/bin/env bash
# Prepare a fresh Ubuntu 22.04 server for Rafiki AI.
# Run as root on the new Alibaba Cloud machine:
#   sudo bash scripts/server-setup.sh
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Run this script as root: sudo bash scripts/server-setup.sh" >&2
  exit 1
fi

DEPLOY_USER="${DEPLOY_USER:-deploy}"
APP_DIR="${APP_DIR:-/opt/rafiki}"

export DEBIAN_FRONTEND=noninteractive

echo "==> Updating packages"
apt-get update
apt-get upgrade -y

echo "==> Installing base packages"
apt-get install -y --no-install-recommends \
  ca-certificates \
  curl \
  git \
  gnupg \
  ufw \
  unattended-upgrades \
  apt-listchanges \
  fail2ban

echo "==> Creating deploy user ${DEPLOY_USER}"
if ! id -u "${DEPLOY_USER}" >/dev/null 2>&1; then
  adduser --disabled-password --gecos "Rafiki deploy" "${DEPLOY_USER}"
fi
mkdir -p "/home/${DEPLOY_USER}/.ssh"
chmod 700 "/home/${DEPLOY_USER}/.ssh"
if [ -f /root/.ssh/authorized_keys ] && [ ! -s "/home/${DEPLOY_USER}/.ssh/authorized_keys" ]; then
  cp /root/.ssh/authorized_keys "/home/${DEPLOY_USER}/.ssh/authorized_keys"
fi
chmod 600 "/home/${DEPLOY_USER}/.ssh/authorized_keys" || true
chown -R "${DEPLOY_USER}:${DEPLOY_USER}" "/home/${DEPLOY_USER}/.ssh"

echo "==> Installing Docker Engine and the Compose plugin"
install -m 0755 -d /etc/apt/keyrings
if [ ! -f /etc/apt/keyrings/docker.asc ]; then
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
fi
. /etc/os-release
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${VERSION_CODENAME} stable" \
  > /etc/apt/sources.list.d/docker.list
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker
usermod -aG docker "${DEPLOY_USER}"

echo "==> Enabling the firewall (SSH, HTTP, HTTPS only)"
ufw default deny incoming
ufw default allow outgoing
ufw allow OpenSSH
ufw allow 80/tcp
ufw allow 443/tcp
ufw --force enable

echo "==> Enabling automatic security updates"
cat >/etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF
systemctl enable --now unattended-upgrades
systemctl enable --now fail2ban

echo "==> Adding 2 GB of swap"
if ! swapon --show | grep -q '/swapfile'; then
  if [ ! -f /swapfile ]; then
    fallocate -l 2G /swapfile || dd if=/dev/zero of=/swapfile bs=1M count=2048
    chmod 600 /swapfile
    mkswap /swapfile
  fi
  swapon /swapfile
fi
if ! grep -q '^/swapfile ' /etc/fstab; then
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

echo "==> Preparing ${APP_DIR}"
mkdir -p "${APP_DIR}"
chown "${DEPLOY_USER}:${DEPLOY_USER}" "${APP_DIR}"

echo "==> Installing daily database backup cron"
CRON_FILE="/etc/cron.d/rafiki-backup"
cat >"${CRON_FILE}" <<EOF
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
15 2 * * * ${DEPLOY_USER} cd ${APP_DIR} && /bin/bash scripts/backup-db.sh >> /var/log/rafiki-backup.log 2>&1
EOF
chmod 644 "${CRON_FILE}"
touch /var/log/rafiki-backup.log
chown "${DEPLOY_USER}:${DEPLOY_USER}" /var/log/rafiki-backup.log

echo
echo "Server setup finished."
echo "Next:"
echo "  1. Log in as ${DEPLOY_USER} (open a new SSH session so the docker group applies)."
echo "  2. Clone the repo into ${APP_DIR}."
echo "  3. Copy .env.example to .env and fill in secrets."
echo "  4. Follow docs/MIGRATION-ALIBABA.md."
echo
echo "If you log in with a key that was only on root, copy that public key to:"
echo "  /home/${DEPLOY_USER}/.ssh/authorized_keys"
