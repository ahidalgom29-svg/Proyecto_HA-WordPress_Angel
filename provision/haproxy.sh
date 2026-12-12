#!/usr/bin/env bash
# Script de aprovisionamiento para el balanceador de base de datos HAProxy
set -e
export DEBIAN_FRONTEND=noninteractive

source /vagrant/.env

# 1. Instalar HAProxy y cliente MariaDB
apt-get update -y
apt-get install -y haproxy mariadb-client

# 2. Configurar HAProxy en modo TCP (puerto 3306) con comprobación de salud de los 3 nodos
cat <<EOF > /etc/haproxy/haproxy.cfg
global
    log /dev/log local0
    log /dev/log local1 notice
    chroot /var/lib/haproxy
    stats socket /run/haproxy/admin.sock mode 660 level admin
    stats timeout 30s
    user haproxy
    group haproxy
    daemon

defaults
    log     global
    mode    tcp
    option  tcplog
    option  dontlognull
    timeout connect 5s
    timeout client  60s
    timeout server  60s

listen galera_cluster
    bind ${IP_HAPROXY}:3306
    mode tcp
    balance roundrobin
    option mysql-check user ${HAPROXY_CHECK_USER}
    server serverdatosAngel  ${IP_DB1}:3306 check inter 2000 rise 2 fall 3
    server serverdatos2Angel ${IP_DB2}:3306 check inter 2000 rise 2 fall 3
    server serverdatos3Angel ${IP_DB3}:3306 check inter 2000 rise 2 fall 3
EOF

# 3. Reiniciar y habilitar el servicio al arranque
systemctl restart haproxy
systemctl enable haproxy