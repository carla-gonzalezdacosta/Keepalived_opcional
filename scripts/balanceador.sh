#!/bin/bash
# balanceador.sh - Balanceador de carga Nginx (balanceadorCarla, única máquina expuesta)
set -e

# --- Variables del proyecto (si no existe .env se usa .env.example) ---
ENV_FILE=/vagrant/.env
[ -f "$ENV_FILE" ] || ENV_FILE=/vagrant/.env.example
source "$ENV_FILE"

export DEBIAN_FRONTEND=noninteractive

echo "Configurando balanceador web..."

apt-get update
apt-get install -y nginx

# --- Configuración del balanceador ---
cat > /etc/nginx/sites-available/balanceador <<'CONF'
# Reparto por turnos entre los dos servidores web.
# Si uno falla 3 veces, se deja de enviarle peticiones durante 10 segundos.
upstream servidores_web {
    server __IP_WEB1__:80 max_fails=3 fail_timeout=10s;
    server __IP_WEB2__:80 max_fails=3 fail_timeout=10s;
}

# Formato de log: muestra el servidor elegido y su hostname (cabecera X-Backend-Server)
log_format balanceador '$remote_addr - [$time_local] "$request" $status '
                       'servidor=$upstream_addr '
                       'hostname=$upstream_http_x_backend_server '
                       'tiempo=$request_time';

server {
    listen 80;
    server_name _;

    # Permite subir imágenes grandes a WordPress
    client_max_body_size 64M;

    access_log /var/log/nginx/access.log balanceador;

    location / {
        proxy_pass http://servidores_web;

        # $http_host conserva el puerto (8080) que usa el visitante
        proxy_set_header Host $http_host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;

        proxy_connect_timeout 3s;
        proxy_next_upstream error timeout http_502 http_503 http_504;
    }
}
CONF

# Sustituir las IPs en la configuración
sed -i "s/__IP_WEB1__/$IP_WEB1/g; s/__IP_WEB2__/$IP_WEB2/g" /etc/nginx/sites-available/balanceador

# Activar el sitio y desactivar el de ejemplo
rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/balanceador /etc/nginx/sites-enabled/balanceador

nginx -t
systemctl enable nginx
systemctl restart nginx

echo "Balanceador web configurado correctamente."
