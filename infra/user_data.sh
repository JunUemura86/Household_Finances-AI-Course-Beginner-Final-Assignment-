#!/bin/bash
# EC2 が初めて起動したときに、自動で1回だけ動く手順（D-9 3-2）
# Docker・docker compose・git を入れ、ec2-user が Docker を使えるようにする
set -euxo pipefail

dnf update -y
dnf install -y docker git

# docker compose（Amazon Linux 2023 の docker には入っていないので、公式の部品を入れる）
mkdir -p /usr/local/lib/docker/cli-plugins
curl -fsSL "https://github.com/docker/compose/releases/latest/download/docker-compose-linux-aarch64" \
  -o /usr/local/lib/docker/cli-plugins/docker-compose
chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

# docker buildx（docker compose で箱を作るときに使う）
curl -fsSL "https://github.com/docker/buildx/releases/download/v0.39.1/buildx-v0.39.1.linux-arm64" \
  -o /usr/local/lib/docker/cli-plugins/docker-buildx
chmod +x /usr/local/lib/docker/cli-plugins/docker-buildx

systemctl enable --now docker
usermod -aG docker ec2-user

# メモリが 2GB と少ないので、箱を作るとき足りなくならないよう、ディスクの一部をメモリの代わりに使う（2GB）
fallocate -l 2G /swapfile
chmod 600 /swapfile
mkswap /swapfile
swapon /swapfile
echo "/swapfile none swap sw 0 0" >> /etc/fstab
