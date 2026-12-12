RAM_STD = 512
RAM_DB  = 1024

Vagrant.configure("2") do |config|
  config.vm.box = "debian/bookworm64"
  config.vm.synced_folder ".", "/vagrant", disabled: false

  # 1. Capa 4: Clúster MariaDB Galera (3 nodos sincronizados)
  [
    { name: "serverdatosAngel",  ip: "192.168.56.41", mode: "bootstrap" },
    { name: "serverdatos2Angel", ip: "192.168.56.42", mode: "join" },
    { name: "serverdatos3Angel", ip: "192.168.56.43", mode: "join" }
  ].each do |node|
    config.vm.define node[:name] do |db|
      db.vm.hostname = node[:name]
      db.vm.network "private_network", ip: node[:ip]
      db.vm.provider "virtualbox" do |vb|
        vb.name = node[:name]
        vb.memory = RAM_DB
        vb.cpus = 1
      end
      db.vm.provision "shell", path: "provision/galera.sh", args: [node[:ip], node[:mode]]
    end
  end

  # 2. Capa 3: Balanceador de base de datos HAProxy
  config.vm.define "proxyBBDDAngel" do |ha|
    ha.vm.hostname = "proxyBBDDAngel"
    ha.vm.network "private_network", ip: "192.168.56.31"
    ha.vm.provider "virtualbox" do |vb|
      vb.name = "proxyBBDDAngel"
      vb.memory = RAM_STD
      vb.cpus = 1
    end
    ha.vm.provision "shell", path: "provision/haproxy.sh"
  end

  # 3. Capa 2: Servidor NFS y motor PHP-FPM
  config.vm.define "serverNFSAngel" do |nfs|
    nfs.vm.hostname = "serverNFSAngel"
    nfs.vm.network "private_network", ip: "192.168.56.23"
    nfs.vm.provider "virtualbox" do |vb|
      vb.name = "serverNFSAngel"
      vb.memory = RAM_STD
      vb.cpus = 1
    end
    nfs.vm.provision "shell", path: "provision/nfs_php.sh"
  end

  # 4. Capa 2: Servidores Web Nginx (2 nodos idénticos)
  [
    { name: "serverweb1Angel", ip: "192.168.56.21" },
    { name: "serverweb2Angel", ip: "192.168.56.22" }
  ].each do |web|
    config.vm.define web[:name] do |w|
      w.vm.hostname = web[:name]
      w.vm.network "private_network", ip: web[:ip]
      w.vm.provider "virtualbox" do |vb|
        vb.name = web[:name]
        vb.memory = RAM_STD
        vb.cpus = 1
      end
      w.vm.provision "shell", path: "provision/web.sh"
    end
  end

  # 5. Capa 1: Balanceador de carga Nginx (único expuesto al equipo anfitrión)
  config.vm.define "balanceadorAngel" do |lb|
    lb.vm.hostname = "balanceadorAngel"
    lb.vm.network "private_network", ip: "192.168.56.11"
    lb.vm.network "forwarded_port", guest: 80, host: 8080, auto_correct: true
    lb.vm.provider "virtualbox" do |vb|
      vb.name = "balanceadorAngel"
      vb.memory = RAM_STD
      vb.cpus = 1
    end
    lb.vm.provision "shell", path: "provision/balanceador.sh"
  end
end