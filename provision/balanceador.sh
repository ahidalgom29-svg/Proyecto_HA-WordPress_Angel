#!/usr/bin/env bash
# Script de aprovisionamiento para el balanceador de carga Nginx (Capa 1)
set -e
export DEBIAN_FRONTEND=noninteractive

source /vagrant/.env

# 1. Instalar Nginx
apt-get update -y
apt-get install -y nginx

# 2. Definir formato de log que registra qué servidor backend atendió cada petición
cat <<EOF > /etc/nginx/conf.d/upstream_log.conf
log_format balanceo '\$remote_addr - \$remote_user [\$time_local] "\$request" '
                    '\$status \$body_bytes_sent "\$http_referer" '
                    '"\$http_user_agent" -> Backend: \$upstream_addr';
EOF

# 3. Configurar upstream con los dos servidores web y tolerancia a fallos
cat <<EOF > /etc/nginx/sites-available/loadbalancer
upstream backend_wordpress {
    server ${IP_WEB1}:80 max_fails=2 fail_timeout=5s;
    server ${IP_WEB2}:80 max_fails=2 fail_timeout=5s;
}

server {
    listen 80 default_server;
    server_name _;

    client_max_body_size 64M;
    access_log /var/log/nginx/access.log balanceo;

    location / {
        proxy_pass http://backend_wordpress;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Host \$http_host;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_next_upstream error timeout invalid_header http_500 http_502 http_503 http_504;
    }
}
EOF

rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/loadbalancer /etc/nginx/sites-enabled/loadbalancer

nginx -t
systemctl restart nginx
systemctl enable nginx