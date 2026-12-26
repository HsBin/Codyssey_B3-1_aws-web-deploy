#!/bin/bash
set -euo pipefail

dnf install -y nginx
install -d -m 0755 /var/www/b3-1
cat >/var/www/b3-1/index.html <<'HTML'
<!doctype html>
<html lang="ko">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>B3-1 웹 서비스</title>
<h1>B3-1 웹 서비스</h1>
<p>서울 리전 EC2에서 제공하는 실습 페이지입니다.</p>
</html>
HTML

cat >/etc/nginx/nginx.conf <<'NGINX'
user nginx;
worker_processes auto;
error_log /var/log/nginx/error.log;
pid /run/nginx.pid;

events {
    worker_connections 1024;
}

http {
    include /etc/nginx/mime.types;
    default_type application/octet-stream;
    access_log /var/log/nginx/access.log;

    server {
        listen 80 default_server;
        server_name _;
        root /var/www/b3-1;

        location = /health {
            default_type text/plain;
            return 200 "OK\n";
        }

        location / {
            try_files $uri $uri/ =404;
        }
    }
}
NGINX
nginx -t
systemctl enable --now nginx
systemctl reload nginx
curl --fail --silent --show-error http://localhost/health
