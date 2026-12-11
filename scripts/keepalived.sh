#!/bin/bash
# keepalived.sh - IP flotante entre los dos balanceadores
# Uso: keepalived.sh <MASTER|BACKUP> <prioridad> <IP_LOCAL>
set -e

ENV_FILE=/vagrant/.env
[ -f "$ENV_FILE" ] || ENV_FILE=/vagrant/.env.example
source "$ENV_FILE"

export DEBIAN_FRONTEND=noninteractive
ESTADO=$1
PRIORIDAD=$2
IP_LOCAL=$3

echo "Configurando Keepalived ($ESTADO)..."

apt-get update
apt-get install -y keepalived

# Interfaz de la red interna: la que tiene la IP local de esta máquina
INTERFAZ=$(ip -o -4 addr show | awk -v ip="$IP_LOCAL" '$4 ~ "^"ip"/" {print $2}')

cat > /etc/keepalived/keepalived.conf <<CONF
vrrp_instance VI_1 {
    state $ESTADO
    interface $INTERFAZ
    virtual_router_id 51
    priority $PRIORIDAD
    advert_int 1

    authentication {
        auth_type PASS
        auth_pass claveHA1
    }

    virtual_ipaddress {
        $IP_VIP/24
    }
}
CONF

systemctl enable keepalived
systemctl restart keepalived

echo "Keepalived configurado."