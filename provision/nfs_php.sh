#!/usr/bin/env bash
# Aprovisionamiento del servidor NFS, motor PHP-FPM e instalación de WordPress (Capa 3)
set -e
export DEBIAN_FRONTEND=noninteractive

# Exportar todas las variables de entorno definidas en .env para que sudo -E las conserve
set -a
source /vagrant/.env
set +a

# 1. Instalar servidor NFS, PHP-FPM con extensiones de WordPress, cliente MariaDB, curl y ufw
apt-get update -y
apt-get install -y nfs-kernel-server php8.2-fpm php8.2-mysql php8.2-curl php8.2-gd \
    php8.2-mbstring php8.2-xml php8.2-zip php8.2-intl mariadb-client curl ufw

# 2. Configurar PHP-FPM para escuchar por socket TCP en 192.168.56.23:9000
# Restringir las peticiones únicamente a las IPs de los dos servidores web
POOL_CONF="/etc/php/8.2/fpm/pool.d/www.conf"
sed -i "s|^listen = .*|listen = ${IP_NFS}:9000|g" "$POOL_CONF"
sed -i "s|^;listen.allowed_clients = .*|listen.allowed_clients = ${IP_WEB1},${IP_WEB2}|g" "$POOL_CONF"
grep -q "^listen.allowed_clients" "$POOL_CONF" || echo "listen.allowed_clients = ${IP_WEB1},${IP_WEB2}" >> "$POOL_CONF"

# Reforzar mediante reglas de cortafuegos (ufw) el acceso exclusivo de web1 y web2 al puerto 9000
ufw --force reset
ufw default allow outgoing
ufw default allow incoming
ufw deny 9000/tcp
ufw insert 1 allow from ${IP_WEB1} to any port 9000 proto tcp
ufw insert 1 allow from ${IP_WEB2} to any port 9000 proto tcp
ufw --force enable

systemctl restart php8.2-fpm
systemctl enable php8.2-fpm

# 3. Descargar WP-CLI e instalar WordPress de forma idempotente en /var/www/wordpress
mkdir -p /var/www/wordpress /var/www/.wp-cli/cache

if [ ! -f /usr/local/bin/wp ]; then
    curl -sO https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar
    chmod +x wp-cli.phar
    mv wp-cli.phar /usr/local/bin/wp
fi

chown -R www-data:www-data /var/www/wordpress /var/www/.wp-cli

# Ejecutar la instalación de WordPress solo si wp-config.php aún no existe
if [ ! -f /var/www/wordpress/wp-config.php ]; then
    sudo -E -u www-data wp core download --path=/var/www/wordpress
    sudo -E -u www-data wp config create \
        --path=/var/www/wordpress \
        --dbname="${DB_NAME}" \
        --dbuser="${DB_USER}" \
        --dbpass="${DB_PASS}" \
        --dbhost="${IP_HAPROXY}:3306" \
        --skip-check

    # Configurar wp-config.php para gestionar correctamente las cabeceras del balanceador inverso
    sudo -E -u www-data wp config set FORCE_SSL_ADMIN false --raw --path=/var/www/wordpress
    sed -i "/require_once ABSPATH . 'wp-settings.php';/i include_once __DIR__ . '/wp-config-extra.php';" /var/www/wordpress/wp-config.php

    sudo -E -u www-data wp core install \
        --path=/var/www/wordpress \
        --url="${WP_URL}" \
        --title="${WP_TITLE}" \
        --admin_user="${WP_ADMIN_USER}" \
        --admin_password="${WP_ADMIN_PASS}" \
        --admin_email="${WP_ADMIN_EMAIL}" \
        --skip-email

    # Instalar paquete de idioma español y activarlo indicando la URL del sitio
    sudo -E -u www-data wp language core install es_ES --url="${WP_URL}" --path=/var/www/wordpress
    sudo -E -u www-data wp site switch-language es_ES --url="${WP_URL}" --path=/var/www/wordpress

    # Personalización: instalar tema Astra y crear una entrada inicial propia
    sudo -E -u www-data wp theme install astra --activate --url="${WP_URL}" --path=/var/www/wordpress
    sudo -E -u www-data wp post create \
        --url="${WP_URL}" \
        --path=/var/www/wordpress \
        --post_type=post \
        --post_title="Despliegue en Alta Disponibilidad completado" \
        --post_content="Entrada publicada automáticamente tras desplegar la pila LEMP en 4 capas con NFS, PHP-FPM remoto, HAProxy y MariaDB Galera." \
        --post_status=publish
fi

# Asegurar que wp-config-extra.php conserva siempre localhost:8080 incluso tras re-aprovisionar
cat <<'EOPHP' > /var/www/wordpress/wp-config-extra.php
<?php
if (isset($_SERVER['HTTP_X_FORWARDED_HOST']) && !empty($_SERVER['HTTP_X_FORWARDED_HOST'])) {
    $_SERVER['HTTP_HOST'] = $_SERVER['HTTP_X_FORWARDED_HOST'];
} else {
    $_SERVER['HTTP_HOST'] = 'localhost:8080';
}
if (isset($_SERVER['HTTP_X_FORWARDED_FOR'])) {
    $ips = explode(',', $_SERVER['HTTP_X_FORWARDED_FOR']);
    $_SERVER['REMOTE_ADDR'] = trim($ips[0]);
}
define('WP_HOME', 'http://localhost:8080');
define('WP_SITEURL', 'http://localhost:8080');
EOPHP

# Ajustar propietario y permisos estándar de WordPress
chown -R www-data:www-data /var/www/wordpress
find /var/www/wordpress -type d -exec chmod 755 {} \;
find /var/www/wordpress -type f -exec chmod 644 {} \;

# 4. Exportar por NFS la carpeta de WordPress únicamente a los dos servidores web con root_squash
cat <<EOF > /etc/exports
/var/www/wordpress ${IP_WEB1}(rw,sync,no_subtree_check,root_squash) ${IP_WEB2}(rw,sync,no_subtree_check,root_squash)
EOF

exportfs -ra
systemctl restart nfs-kernel-server
systemctl enable nfs-kernel-server