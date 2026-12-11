#!/bin/bash
# nfs_php.sh - Servidor NFS + PHP-FPM + WordPress (serverNFSCarla)
set -e

# --- Variables del proyecto (si no existe .env se usa .env.example) ---
ENV_FILE=/vagrant/.env
[ -f "$ENV_FILE" ] || ENV_FILE=/vagrant/.env.example
source "$ENV_FILE"

export DEBIAN_FRONTEND=noninteractive
WP_DIR=/var/www/html/wordpress

echo "Configurando servidor NFS y PHP-FPM..."

# --- Instalación de paquetes (incluye el cliente de MariaDB para las pruebas) ---
apt-get update
apt-get install -y \
  nfs-kernel-server \
  php-fpm \
  php-mysql \
  php-curl \
  php-gd \
  php-mbstring \
  php-xml \
  php-zip \
  php-intl \
  mariadb-client \
  curl \
  tar

# --- Descargar WordPress solo si todavía no está ---
mkdir -p "$WP_DIR"
if [ ! -f "$WP_DIR/wp-settings.php" ]; then
  curl -fL https://wordpress.org/latest.tar.gz -o /tmp/wordpress.tar.gz
  tar -xzf /tmp/wordpress.tar.gz -C /tmp
  cp -a /tmp/wordpress/. "$WP_DIR/"
  rm -rf /tmp/wordpress /tmp/wordpress.tar.gz
fi

# --- wp-config.php: se crea una sola vez (así las claves no cambian al relanzar) ---
if [ ! -f "$WP_DIR/wp-config.php" ]; then

  # Claves de seguridad aleatorias
  SALTS=""
  for CLAVE in AUTH_KEY SECURE_AUTH_KEY LOGGED_IN_KEY NONCE_KEY \
               AUTH_SALT SECURE_AUTH_SALT LOGGED_IN_SALT NONCE_SALT; do
    VALOR=$(tr -dc 'A-Za-z0-9!@#%^*_=+' < /dev/urandom | head -c 64)
    SALTS+="define( '$CLAVE', '$VALOR' );"$'\n'
  done

  cat > "$WP_DIR/wp-config.php" <<PHP
<?php
// Base de datos: WordPress se conecta SOLO a través de HAProxy
define( 'DB_NAME', '$DB_NAME' );
define( 'DB_USER', '$DB_USER' );
define( 'DB_PASSWORD', '$DB_PASSWORD' );
define( 'DB_HOST', '$IP_HAPROXY' );
define( 'DB_CHARSET', 'utf8mb4' );
define( 'DB_COLLATE', '' );

$SALTS
\$table_prefix = 'wp_';
define( 'WP_DEBUG', false );

// Configuración para funcionar detrás de un balanceador (proxy inverso)
if ( isset( \$_SERVER['HTTP_X_FORWARDED_PROTO'] ) && \$_SERVER['HTTP_X_FORWARDED_PROTO'] === 'https' ) {
    \$_SERVER['HTTPS'] = 'on';
}
// La dirección del sitio se toma de la petición (incluye el puerto mapeado 8080)
if ( isset( \$_SERVER['HTTP_HOST'] ) ) {
    define( 'WP_HOME', 'http://' . \$_SERVER['HTTP_HOST'] );
    define( 'WP_SITEURL', 'http://' . \$_SERVER['HTTP_HOST'] );
}

if ( ! defined( 'ABSPATH' ) ) {
    define( 'ABSPATH', __DIR__ . '/' );
}
require_once ABSPATH . 'wp-settings.php';
PHP
fi

# --- Permisos ---
chown -R www-data:www-data "$WP_DIR"
find "$WP_DIR" -type d -exec chmod 755 {} \;
find "$WP_DIR" -type f -exec chmod 644 {} \;
chmod 640 "$WP_DIR/wp-config.php"

# --- PHP-FPM por TCP, solo para los dos servidores web ---
PHP_VERSION=$(ls /etc/php | sort -V | tail -1)

cat > /etc/php/$PHP_VERSION/fpm/pool.d/www.conf <<CONF
[www]
user = www-data
group = www-data

listen = $IP_NFS:9000
listen.allowed_clients = $IP_WEB1,$IP_WEB2

pm = dynamic
pm.max_children = 10
pm.start_servers = 2
pm.min_spare_servers = 1
pm.max_spare_servers = 3

clear_env = no
CONF

# Límites de subida de ficheros (imágenes de WordPress)
cat > /etc/php/$PHP_VERSION/fpm/conf.d/99-wordpress.ini <<CONF
upload_max_filesize = 64M
post_max_size = 64M
CONF

systemctl enable php$PHP_VERSION-fpm
systemctl restart php$PHP_VERSION-fpm

# --- NFS: se exporta solo a los dos servidores web, con root_squash ---
cat > /etc/exports <<CONF
$WP_DIR $IP_WEB1(rw,sync,root_squash,no_subtree_check) $IP_WEB2(rw,sync,root_squash,no_subtree_check)
CONF

systemctl enable --now nfs-kernel-server
exportfs -ra

echo "Servidor NFS y PHP-FPM configurado."
