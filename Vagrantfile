Vagrant.configure("2") do |config|

  # Imagen Debian 12
  config.vm.box = "debian/bookworm64"
  config.vm.box_check_update = false

  
  # ---------- CAPA 4: CLÚSTER MARIADB GALERA ----------

  # Nodo 1 (crea el clúster)
  config.vm.define "serverdatosCarla" do |vm|
    vm.vm.hostname = "serverdatosCarla"
    vm.vm.network "private_network", ip: "192.168.100.21", virtualbox__intnet: true

    vm.vm.provision "shell", path: "scripts/mariadb_galera.sh", args: ["1"]

    vm.vm.provider "virtualbox" do |vb|
      vb.memory = "1024"
      vb.cpus = 1
    end
  end

  # Nodo 2
  config.vm.define "serverdatos2Carla" do |vm|
    vm.vm.hostname = "serverdatos2Carla"
    vm.vm.network "private_network", ip: "192.168.100.22", virtualbox__intnet: true

    vm.vm.provision "shell", path: "scripts/mariadb_galera.sh", args: ["2"]

    vm.vm.provider "virtualbox" do |vb|
      vb.memory = "1024"
      vb.cpus = 1
    end
  end

  # Nodo 3
  config.vm.define "serverdatos3Carla" do |vm|
    vm.vm.hostname = "serverdatos3Carla"
    vm.vm.network "private_network", ip: "192.168.100.23", virtualbox__intnet: true

    vm.vm.provision "shell", path: "scripts/mariadb_galera.sh", args: ["3"]

    vm.vm.provider "virtualbox" do |vb|
      vb.memory = "1024"
      vb.cpus = 1
    end
  end

  # ---------- CAPA 2: BACKEND ----------

  # Servidor NFS + PHP-FPM (debe estar antes que los servidores web)
  config.vm.define "serverNFSCarla" do |vm|
    vm.vm.hostname = "serverNFSCarla"
    vm.vm.network "private_network", ip: "192.168.100.13", virtualbox__intnet: true

    vm.vm.provision "shell", path: "scripts/nfs_php.sh"

    vm.vm.provider "virtualbox" do |vb|
      vb.memory = "768"
      vb.cpus = 1
    end
  end

  # ---------- CAPA 3: BALANCEADOR DE BASE DE DATOS ----------

  config.vm.define "proxyBBDDCarla" do |vm|
    vm.vm.hostname = "proxyBBDDCarla"
    vm.vm.network "private_network", ip: "192.168.100.14", virtualbox__intnet: true

    vm.vm.provision "shell", path: "scripts/haproxy.sh"

    vm.vm.provider "virtualbox" do |vb|
      vb.memory = "512"
      vb.cpus = 1
    end
  end

  # ---------- CAPA 2: SERVIDORES WEB ----------

  # Servidor web 1
  config.vm.define "serverweb1Carla" do |vm|
    vm.vm.hostname = "serverweb1Carla"
    vm.vm.network "private_network", ip: "192.168.100.11", virtualbox__intnet: true

    vm.vm.provision "shell", path: "scripts/servidor_web.sh"

    vm.vm.provider "virtualbox" do |vb|
      vb.memory = "512"
      vb.cpus = 1
    end
  end

  # Servidor web 2
  config.vm.define "serverweb2Carla" do |vm|
    vm.vm.hostname = "serverweb2Carla"
    vm.vm.network "private_network", ip: "192.168.100.12", virtualbox__intnet: true

    vm.vm.provision "shell", path: "scripts/servidor_web.sh"

    vm.vm.provider "virtualbox" do |vb|
      vb.memory = "512"
      vb.cpus = 1
    end
  end

  # ---------- CAPA 1: BALANCEADORES WEB ----------

  # Balanceador 1 (principal, MASTER). Es el único expuesto al anfitrión
  config.vm.define "balanceadorCarla" do |vm|
    vm.vm.hostname = "balanceadorCarla"
    vm.vm.network "private_network", ip: "192.168.100.10", virtualbox__intnet: true
    vm.vm.network "forwarded_port", guest: 80, host: 8080, host_ip: "127.0.0.1", id: "http"

    vm.vm.provision "shell", path: "scripts/balanceador.sh"
    # NUEVO: Keepalived como MASTER (prioridad 150)
    vm.vm.provision "shell", path: "scripts/keepalived.sh", args: ["MASTER", "150", "192.168.100.10"]

    vm.vm.provider "virtualbox" do |vb|
      vb.memory = "512"
      vb.cpus = 1
    end
  end

  # NUEVO: Balanceador 2 (reserva, BACKUP). Sin reenvío de puerto al anfitrión
  config.vm.define "balanceador2Carla" do |vm|
    vm.vm.hostname = "balanceador2Carla"
    vm.vm.network "private_network", ip: "192.168.100.15", virtualbox__intnet: true

    vm.vm.provision "shell", path: "scripts/balanceador.sh"
    vm.vm.provision "shell", path: "scripts/keepalived.sh", args: ["BACKUP", "100", "192.168.100.15"]

    vm.vm.provider "virtualbox" do |vb|
      vb.memory = "512"
      vb.cpus = 1
    end
  end

end