#!/usr/bin/env bash
# Aprovisionamiento de cada nodo del clúster MariaDB Galera (Capa 4)
set -e
export DEBIAN_FRONTEND=noninteractive

# Cargar las variables de entorno definidas en .env
source /vagrant/.env

# Parámetros recibidos desde Vagrantfile: IP del nodo y modo (bootstrap o join)
NODE_IP="$1"
NODE_MODE="$2"

# 1. Instalar MariaDB Server, la librería Galera 4 y rsync para transferencia de estado (SST)
apt-get update -y
apt-get install -y mariadb-server galera-4 rsync

# 2. Detener el servicio MariaDB antes de escribir la configuración del clúster
systemctl stop mariadb || true

# 3. Configurar MariaDB para escuchar solo en la red interna y unirse al clúster Galera
cat <<EOF > /etc/mysql/mariadb.conf.d/60-galera.cnf
[mysqld]
# Escuchar únicamente en la interfaz de red privada del nodo
bind-address = ${NODE_IP}
binlog_format = ROW
default_storage_engine = InnoDB
innodb_autoinc_lock_mode = 2
innodb_flush_log_at_trx_commit = 0

# Configuración de replicación síncrona Galera
wsrep_on = ON
wsrep_provider = /usr/lib/galera/libgalera_smm.so
wsrep_cluster_name = "galera_angel_cluster"
wsrep_cluster_address = "gcomm://${IP_DB1},${IP_DB2},${IP_DB3}"
wsrep_node_address = "${NODE_IP}"
wsrep_node_name = "$(hostname)"
wsrep_sst_method = rsync
EOF

# 4. Arrancar el nodo: el primer nodo inicializa el clúster nuevo y los demás se unen
if [ "$NODE_MODE" == "bootstrap" ]; then
    # Permitir bootstrap seguro en caso de re-ejecución del script
    if [ -f /var/lib/mysql/grastate.dat ]; then
        sed -i 's/safe_to_bootstrap: 0/safe_to_bootstrap: 1/g' /var/lib/mysql/grastate.dat
    fi
    galera_new_cluster
else
    # Limpiar caché previa si existiera antes de sincronizar con el clúster
    rm -f /var/lib/mysql/galera.cache /var/lib/mysql/grastate.dat
    systemctl start mariadb
fi

systemctl enable mariadb

# 5. En el nodo inicial, crear la base de datos y usuarios (se replican automáticamente al resto)
# El usuario de WordPress solo tiene permiso para conectarse desde la IP de HAProxy
if [ "$NODE_MODE" == "bootstrap" ]; then
    sleep 3
    mysql -u root <<EOSQL
CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '${DB_USER}'@'${IP_HAPROXY}' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'${IP_HAPROXY}';
CREATE USER IF NOT EXISTS '${HAPROXY_CHECK_USER}'@'${IP_HAPROXY}';
FLUSH PRIVILEGES;
EOSQL
fi