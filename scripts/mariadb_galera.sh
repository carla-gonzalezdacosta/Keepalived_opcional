#!/bin/bash
# mariadb_galera.sh - Nodo del clúster MariaDB Galera
# Uso: mariadb_galera.sh <1|2|3>
set -e

# --- Variables del proyecto (si no existe .env se usa .env.example) ---
ENV_FILE=/vagrant/.env
[ -f "$ENV_FILE" ] || ENV_FILE=/vagrant/.env.example
source "$ENV_FILE"

export DEBIAN_FRONTEND=noninteractive

# Número de nodo recibido desde el Vagrantfile
NODO=$1

DB_NAME="${DB_NAME:-wordpress}"
DB_USER="${DB_USER:-wordpress}"
DB_PASSWORD="${DB_PASSWORD:?Falta DB_PASSWORD en el .env}"
HAPROXY_CHECK_USER="${HAPROXY_CHECK_USER:-haproxy_check}"

IP1="$IP_DB1"
IP2="$IP_DB2"
IP3="$IP_DB3"

case "$NODO" in
  1) IP_LOCAL="$IP1" ;;
  2) IP_LOCAL="$IP2" ;;
  3) IP_LOCAL="$IP3" ;;
  *) echo "Identificador de nodo incorrecto: usa 1, 2 o 3"; exit 1 ;;
esac

# Marca para saber si el nodo ya se inició alguna vez.
# Está fuera de /var/lib/mysql para que la sincronización SST no la copie a otros nodos.
MARCA=/var/lib/galera_iniciado

echo "Configurando nodo Galera $NODO..."

# --- Instalación ---
apt-get update
apt-get install -y mariadb-server galera-4 rsync netcat-openbsd

# --- Configuración de Galera (se sobrescribe: se puede relanzar sin duplicar) ---
cat > /etc/mysql/mariadb.conf.d/60-galera.cnf <<CONF
[mysqld]
# Solo escucha en la red interna
bind-address=$IP_LOCAL
default_storage_engine=InnoDB
binlog_format=ROW
innodb_autoinc_lock_mode=2

wsrep_on=ON
wsrep_provider=/usr/lib/galera/libgalera_smm.so
wsrep_cluster_name="wordpress_cluster"
wsrep_cluster_address="gcomm://$IP1,$IP2,$IP3"
wsrep_node_address="$IP_LOCAL"
wsrep_node_name="nodo$NODO"
wsrep_sst_method=rsync
CONF

# Espera a que el nodo local esté sincronizado con el clúster
esperar_sincronizado() {
  for i in $(seq 1 60); do
    if mariadb -e "SHOW STATUS LIKE 'wsrep_local_state_comment'" 2>/dev/null | grep -q Synced; then
      return 0
    fi
    sleep 2
  done
  echo "El nodo no llegó al estado Synced"
  return 1
}

if [ "$NODO" = "1" ]; then

  # --- Nodo 1: crea el clúster la primera vez ---
  if [ ! -f "$MARCA" ]; then
    systemctl stop mariadb || true
    galera_new_cluster
    touch "$MARCA"
  else
    # Si ya está en marcha no hace nada
    systemctl start mariadb
  fi

  esperar_sincronizado

  # Base de datos y usuarios (se replican solos al resto de nodos)
  mariadb <<SQL
CREATE DATABASE IF NOT EXISTS $DB_NAME;
CREATE USER IF NOT EXISTS '$DB_USER'@'$IP_HAPROXY' IDENTIFIED BY '$DB_PASSWORD';
ALTER USER '$DB_USER'@'$IP_HAPROXY' IDENTIFIED BY '$DB_PASSWORD';
GRANT ALL PRIVILEGES ON $DB_NAME.* TO '$DB_USER'@'$IP_HAPROXY';
-- Usuario sin contraseña ni permisos, solo para las comprobaciones de HAProxy
CREATE USER IF NOT EXISTS '$HAPROXY_CHECK_USER'@'$IP_HAPROXY';
FLUSH PRIVILEGES;
SQL

else

  # --- Nodos 2 y 3: esperan al nodo 1 y se unen al clúster ---
  for i in $(seq 1 100); do
    nc -z "$IP1" 4567 && break
    echo "Esperando al nodo 1 ($i/100)..."
    sleep 3
  done

  if [ ! -f "$MARCA" ]; then
    systemctl stop mariadb || true
    systemctl start mariadb
    touch "$MARCA"
  else
    systemctl start mariadb
  fi

  esperar_sincronizado

fi

# Arrancar MariaDB con el sistema
systemctl enable mariadb

echo "Nodo $NODO configurado."
