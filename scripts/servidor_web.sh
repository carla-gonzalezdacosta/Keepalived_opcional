#!/bin/bash
# servidor_web.sh - Servidor web Nginx (el mismo script para serverweb1 y serverweb2)
set -e

# --- Variables del proyecto (si no existe .env se usa .env.example) ---
ENV_FILE=/vagrant/.env
[ -f "$ENV_FILE" ] || ENV_FILE=/vagrant/.env.example
source "$ENV_FILE"

export DEBIAN_FRONTEND=noninteractive
MONTAJE=/var/www/html/wordpress
ORIGEN="$IP_NFS:/var/www/html/wordpress"

echo "Configurando servidor web..."

# --- Instalación de Nginx y cliente NFS ---
apt-get update
apt-get install -y nginx nfs-common

# --- Montaje NFS de la carpeta de WordPress ---
mkdir -p "$MONTAJE"

# Montaje automático al arrancar (solo se añade una vez)
if ! grep -qF "$ORIGEN" /etc/fstab; then
  echo "$ORIGEN $MONTAJE nfs defaults,_netdev,nofail 0 0" >> /etc/fstab
  systemctl daemon-reload
fi

# Montar ahora (solo si no está montado ya), esperando a que el NFS esté listo
if ! mountpoint -q "$MONTAJE"; then
  for i in $(seq 1 60); do
    mount "$MONTAJE" && break
    echo "Esperando al servidor NFS ($i/60)..."
    sleep 5
  done
fi
mountpoint -q "$MONTAJE" || { echo "No se pudo montar $ORIGEN"; exit 1; }

# Nginx no debe arrancar antes de que esté montado el NFS (por ejemplo, tras un reinicio)
mkdir -p /etc/systemd/system/nginx.service.d
cat > /etc/systemd/system/nginx.service.d/espera-nfs.conf <<'CONF'
[Unit]
RequiresMountsFor=/var/www/html/wordpress
CONF
systemctl daemon-reload

# --- Configuración de Nginx ---
cat > /etc/nginx/sites-available/wordpress <<'CONF'
server {
    listen 80;
    server_name _;

    root /var/www/html/wordpress;
    index index.php index.html;

    # Permite subir imágenes grandes
    client_max_body_size 64M;

    # Cada respuesta indica qué servidor la ha dado
    add_header X-Backend-Server $hostname always;

    # En el log aparece la IP del visitante, no la del balanceador
    # (se aceptan los dos balanceadores)
    set_real_ip_from __IP_BALANCEADOR__;
    set_real_ip_from __IP_BALANCEADOR2__;   # NUEVO
    real_ip_header X-Forwarded-For;

    location / {
        try_files $uri $uri/ /index.php?$args;
    }

    # El PHP se ejecuta en PHP-FPM, en serverNFS, por TCP
    location ~ \.php$ {
        try_files $uri =404;
        include fastcgi_params;
        fastcgi_pass __IP_NFS__:9000;
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
    }

    location ~ /\.ht {
        deny all;
    }
}
CONF

# Sustituir las IPs en la configuración   # NUEVO: se añade __IP_BALANCEADOR2__
sed -i "s/__IP_BALANCEADOR__/$IP_BALANCEADOR/g; s/__IP_BALANCEADOR2__/$IP_BALANCEADOR2/g; s/__IP_NFS__/$IP_NFS/g" /etc/nginx/sites-available/wordpress

# NUEVO: HTTP_HOST con $http_host para que no se pierda el puerto (8080) y WordPress no redirija mal
sed -i 's/^\(fastcgi_param[[:space:]]\+HTTP_HOST[[:space:]]\+\)\$host;/\1$http_host;/' /etc/nginx/fastcgi_params

# Activar el sitio y desactivar el de ejemplo
rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/wordpress /etc/nginx/sites-enabled/wordpress

nginx -t
systemctl enable nginx
systemctl restart nginx

echo "Servidor web configurado correctamente."