#!/bin/sh
# nginx が起動するときに、どちらの設定を使うかを選ぶ（D-9 2-2）
# - 証明書がまだない：HTTP だけ（証明書を取るための入口だけを開ける）
# - 証明書がある　　：HTTPS（HTTP で来たら HTTPS に切り替える）
# 選んだ設定の中の ${APP_DOMAIN} は、このあと nginx の標準の手順が .env の値に置き換える
set -eu

mkdir -p /etc/nginx/templates

if [ -f "/etc/letsencrypt/live/${APP_DOMAIN}/fullchain.pem" ]; then
  cp /etc/nginx/site-templates/https.conf.template /etc/nginx/templates/default.conf.template
  echo "choose-site: 証明書があるので HTTPS の設定を使います"
else
  cp /etc/nginx/site-templates/http-only.conf.template /etc/nginx/templates/default.conf.template
  echo "choose-site: 証明書がまだないので HTTP だけの設定を使います"
fi
