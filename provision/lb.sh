#!/usr/bin/env bash
# Aprovisionamiento del balanceador de carga inverso Nginx (Capa 1)
set -e
export DEBIAN_FRONTEND=noninteractive

source /vagrant/.env

# 1. Instalar Nginx
apt-get update -y
apt-get install -y nginx

# 2. Configurar formato de log personalizado para registrar el servidor backend elegido
cat <<'EOF' > /etc/nginx/conf.d/lb_log_format.conf
log_format balanceo_log '$remote_addr - $remote_user [$time_local] "$request" '
                        '$status $body_bytes_sent "$http_referer" '
                        '"$http_user_agent" -> Backend: $upstream_addr';
EOF

# 3. Configurar el upstream (Round-Robin) y el proxy inverso conservando el puerto en Host
cat <<EOF > /etc/nginx/sites-available/wordpress_lb
upstream backend_webs {
    server ${IP_WEB1}:80 max_fails=2 fail_timeout=5s;
    server ${IP_WEB2}:80 max_fails=2 fail_timeout=5s;
}

server {
    listen 80 default_server;
    server_name _;

    access_log /var/log/nginx/access.log balanceo_log;
    error_log  /var/log/nginx/error.log;

    client_max_body_size 64M;

    location / {
        proxy_pass http://backend_webs;
        proxy_http_version 1.1;

        # Conservar el host con puerto (localhost:8080) e IP real del visitante
        proxy_set_header Host \$http_host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Forwarded-Proto \$scheme;

        # Tiempos de espera para conmutación rápida ante caída de un servidor web
        proxy_connect_timeout 3s;
        proxy_send_timeout 30s;
        proxy_read_timeout 30s;
        proxy_next_upstream error timeout http_502 http_503 http_504;
    }
}
EOF

rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/wordpress_lb /etc/nginx/sites-enabled/wordpress_lb

nginx -t
systemctl restart nginx
systemctl enable nginx