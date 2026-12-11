#!/bin/bash
# haproxy.sh - Balanceador de base de datos (proxyBBDDCarla)
set -e

# --- Variables del proyecto (si no existe .env se usa .env.example) ---
ENV_FILE=/vagrant/.env
[ -f "$ENV_FILE" ] || ENV_FILE=/vagrant/.env.example
source "$ENV_FILE"

export DEBIAN_FRONTEND=noninteractive
HAPROXY_CHECK_USER="${HAPROXY_CHECK_USER:-haproxy_check}"

echo "Configurando HAProxy..."

apt-get update
apt-get install -y haproxy

# --- Configuración (se sobrescribe: se puede relanzar sin duplicar) ---
cat > /etc/haproxy/haproxy.cfg <<CONF
global
    log /dev/log local0
    chroot /var/lib/haproxy
    stats socket /run/haproxy/admin.sock mode 660 level admin
    stats timeout 30s
    user haproxy
    group haproxy
    daemon
    maxconn 4096

defaults
    log global
    mode tcp
    option tcplog
    timeout connect 5s
    timeout client 1m
    timeout server 1m

# Recibe las conexiones de WordPress
frontend mysql_frontend
    bind $IP_HAPROXY:3306
    default_backend mysql_backend

# Reparte las conexiones entre los nodos Galera y retira el que cae
backend mysql_backend
    balance roundrobin
    option mysql-check user $HAPROXY_CHECK_USER

    server nodo1 $IP_DB1:3306 check inter 2s fall 3 rise 2
    server nodo2 $IP_DB2:3306 check inter 2s fall 3 rise 2
    server nodo3 $IP_DB3:3306 check inter 2s fall 3 rise 2
CONF

# Comprobar la configuración antes de aplicarla
haproxy -c -f /etc/haproxy/haproxy.cfg

systemctl enable haproxy
systemctl restart haproxy

echo "HAProxy configurado correctamente."