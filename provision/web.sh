#!/usr/bin/env bash
# Script de aprovisionamiento para los servidores web Nginx (serverweb1 y serverweb2)
set -e
export DEBIAN_FRONTEND=noninteractive

source /vagrant/.env

# 1. Instalar Nginx y el cliente NFS
apt-get update -y
apt-get install -y nginx nfs-common

# 2. Montar la carpeta de WordPress por NFS y dejarla fija en /etc/fstab
mkdir -p /var/www/wordpress

if ! grep -q "${IP_NFS}:/var/www/wordpress" /etc/fstab; then
    echo "${IP_NFS}:/var/www/wordpress /var/www/wordpress nfs defaults,_netdev 0 0" >> /etc/fstab
fi

mount -a

# 3. Configurar formato de log para registrar la IP real del visitante
cat <<EOF > /etc/nginx/conf.d/realip_log.conf
log_format visitante '\$http_x_forwarded_for - \$remote_user [\$time_local] '
                     '"\$request" \$status \$body_bytes_sent '
                     '"\$http_referer" "\$http_user_agent"';
EOF

# 4. Configurar el sitio Nginx enviando PHP al motor remoto por TCP y añadiendo cabecera hostname
cat <<EOF > /etc/nginx/sites-available/wordpress
server {
    listen 80 default_server;
    server_name _;

    root /var/www/wordpress;
    index index.php index.html;

    client_max_body_size 64M;

    # Log con la IP del cliente real enviada por el balanceador
    access_log /var/log/nginx/access.log visitante;
    error_log  /var/log/nginx/error.log;

    # Cabecera HTTP identificando el servidor web que responde
    add_header X-Backend-Server "\$hostname" always;

    # Confiar en la cabecera X-Forwarded-For enviada por el balanceador
    set_real_ip_from ${IP_LB};
    real_ip_header X-Forwarded-For;

    location / {
        try_files \$uri \$uri/ /index.php?\$args;
    }

    location ~ \.php\$ {
        include fastcgi_params;
        fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
        fastcgi_param HTTP_X_FORWARDED_HOST \$http_x_forwarded_host;
        fastcgi_param HTTP_X_FORWARDED_FOR \$http_x_forwarded_for;
        fastcgi_pass ${IP_NFS}:9000;
    }
}
EOF

rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/wordpress /etc/nginx/sites-enabled/wordpress

nginx -t
systemctl restart nginx
systemctl enable nginx