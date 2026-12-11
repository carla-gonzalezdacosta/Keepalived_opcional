# Práctica opcional: Balanceador en alta disponibilidad con Keepalived
## IWEB - ASIR 2
### Carla González Da Costa

## ÍNDICE:
1. Introducción
2. Direccionamiento
3. Modificación del script servidor_web.sh
4. Crear script keepalived.sh
5. Actualizar el Vagrantfile
6. Comprobar quién tiene la IP flotante
7. Probar desde `serverNFSCarla`
8. Simular la caída del balanceador principal
9. Repetir las peticiones
10. Volver a levantar el principal
11. Screencash


## 1. Introducción
En la práctica anterior monté un WordPress en una arquitectura de cuatro capas con alta disponibilidad: dos servidores web, un servidor NFS con PHP-FPM, un clúster MariaDB Galera de tres nodos con HAProxy y un balanceador Nginx delante de todo. Aun así, la infraestructura tenía un punto débil: **el balanceador web era único**, de modo que, si se apagaba, nadie podía acceder a la web aunque el resto de las máquinas siguiera funcionando.

En esta segunda práctica soluciono ese problema duplicando el balanceador. Añado una novena máquina, `balanceador2Carla` (192.168.100.15), con la misma configuración de Nginx que el primero, y utilizo **Keepalived** para que los dos compartan una **IP flotante**, la 192.168.100.100. Si el principal falla, siempre habrá el segundo balanceador que lo respalde, por lo que los servidores web seguirá recibiendo peticiones. 

Además, he adaptado el script de los servidores web para que reconozcan la IP real del visitante venga por el balanceador que venga.

## 2. Direccionamiento
Lo primero que hay que hacer es decidir que IPs nueva voy ha utilizar pero siguiendo la red de la práctica 2, en este caso es 192.168.100.0/24, 
por lo tanto las IPs seleccionas son:
| Elemento | Dirección IP | Función |
|----------|--------------|---------|
| balanceadorCarla | 192.168.100.10 | Balanceador principal (MASTER) |
| balanceador2Carla | 192.168.100.15 | Balanceador de reserva (BACKUP) |
| IP flotante | 192.168.100.100 | Dirección compartida por los dos balanceadores (IP Flotante) |

![Edición de .env con nuevas IPs](images_opcional/nuevas_ips.png)

## 3. Modificación del script servidor_web.sh
Modifico `servidor_web.sh` para que los servidores web acepten la IP real del visitante enviada por cualquiera de los dos balanceadores, y no solo por el primero. Después aplico el cambio con `vagrant provision` en ambos servidores.

![Modificación script servidores web](images_opcional/modif_sweb_sh.png)

Lo que he configurado es:
- set_real_ip_from __IP_BALANCEADOR2__; hace que el servidor web también confíe en el segundo balanceador para leer la IP real del visitante.
- El primer sed sustituye también el marcador del balanceador 2 por la IP del .env (IP_BALANCEADOR2).

Una vez modificado, enciendo las máquinas para que se hagan las modificaciones.

## 4. Crear script keepalived.sh
Ahora tengo que crear el script llamado `keepalived.sh`, el cual sirve para que los dos balanceadores compartan una IP flotante (192.168.100.100), de forma que, si uno se cae, el otro siga atendiendo las peticiones sin que nadie tenga que tocar nada.
Además, los balanceadores usan el protocolo VRRP entre ellos, es decir, el principal manda un mensaje cada segundo diciendo "sigo vivo". Si el de reserva deja de recibirlo, entiende que el principal ha caído y se queda con la IP.

![script nuevo keepalived.sh](images_opcional/script_keepalived.png)


## 5. Actualizar el Vagrantfile
Voy a editar el vagrantfile para que se cree la máquina del segundo balanceador `balanceador2Carla` y para que el balanceador principal ejecute el script de keepalived.sh

![Vagrantfile actualizado](images_opcional/edicion_vagrantfile.png)

Una vez modificado, levanto todo y ejecuto el provisionamiento de `balanceadorCarla` para que se haga ese cambio de keepalived. 

![9 máquinas](images_opcional/9_vm.png)


## 6. Comprobar quién tiene la IP flotante
Para ello, entro por ssh a cada uno de los balanceadores y mediante el comando `ip a` veo que adaptador de qué balanceador tiene la IP 192.168.100.100

![ip flotante](images_opcional/ip_flotante.png)

Como se observa en la imagen, la IP flotante la tiene el balanceador principal, por lo que actúa como MASTER, mientras que el balanceador2 espera como BACKUP:

## 7. Probar desde `serverNFSCarla`
![conexión por serverNFS](images_opcional/conexion_nfs.png)

Como se observa en la imagen desde serverNFS hago seis peticiones a la IP flotante:
- La IP flotante (192.168.100.100) responde, así que el balanceador que la tiene está funcionando.
- Nginx reparte las peticiones por turnos (round robin) entre los dos servidores web.
- Los dos servidores web están vivos y sirviendo WordPress.


## 8. Simular la caída del balanceador principal

```bash
vagrant halt balanceadorCarla
vagrant ssh balanceador2Carla -c "ip a"
```
 Apago el balanceador principal y luego me conecto al secundario para comprobar si ahora se le ha asignado la IP flotante a él.

![ip a balanceador2](images_opcional/ipa_balanceador2.png)
 
## 9. Repetir las peticiones
Vuelvo a enviar las peticiones desde el servidor NFS. Sin embargo, ahora debe seguir respondiendo pero desde el `balanceador2Carla`

![peticiones a balanceador2](images_opcional/peticiones_balanceador2.png)

Como se observa en la imagen de arriba, aunque el balanceador principal esté apagado, la web sigue respondiendo.

## 10. Volver a levantar el principal
```bash
vagrant up balanceadorCarla
vagrant ssh balanceadorCarla -c "ip a"
```

Con la configuración por defecto de Keepalived, el principal recupera la IP en cuanto vuelve (por tener mayor prioridad) y el de reserva la suelta.

![balanceador vuelve a tener ip flotante](images_opcional/paso10.png)

## 11. Screncash
Adjunto el enlace del vídeo de las comprobaciones de esta práctica:
[screencashh keepalived](https://drive.google.com/file/d/1wazQ3W7bun32HpNGxqtKnf9vp8O6kFcX/view?usp=sharing)






