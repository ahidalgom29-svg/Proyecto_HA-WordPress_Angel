# Despliegue de WordPress en Alta Disponibilidad (4 Capas) con Vagrant

**Estudiante:** Ángel Hidalgo Morales  
**Curso:** 2º ASIR (Administración de Sistemas Informáticos en Red)  
**Módulo:** Implantación de Aplicaciones Web  

---

## 1. Descripción y Arquitectura del Sistema

Este proyecto automatiza mediante **Vagrant** y **VirtualBox** el despliegue de un sitio WordPress en **Alta Disponibilidad (HA)** dividido en **4 capas** sobre una red privada (`192.168.56.0/24`). La idea es evitar puntos únicos de fallo tanto en los servidores web como en la base de datos, centralizando además los archivos de WordPress y el procesamiento PHP.

### Estructura por capas

1. **Capa 1 - Balanceador de carga (`balanceadorAngel`):** Recibe las peticiones del exterior por el puerto `8080` y las reparte en *round-robin* mediante Nginx hacia los dos servidores web.
2. **Capa 2 - Servidores web (`serverweb1Angel` y `serverweb2Angel`):** Sirven el contenido estático con Nginx y envían las peticiones PHP al servidor de aplicación por TCP.
3. **Capa 3 - Aplicación y almacenamiento (`serverNFSAngel`):** Ejecuta PHP 8.2-FPM escuchando en red (puerto `9000`) y comparte el directorio `/var/www/wordpress` por NFS a los dos servidores web.
4. **Capa 4 - Balanceo y clúster de base de datos (`proxyBBDDAngel` + 3 nodos Galera):** HAProxy reparte las consultas SQL por el puerto `3306` entre los tres nodos de MariaDB Galera (`serverdatosAngel`, `serverdatos2Angel` y `serverdatos3Angel`), que replican los datos de forma síncrona.

### Inventario de Máquinas Virtuales

| Capa | Nombre VM | Dirección IP | Servicios Principales | RAM Asignada |
| :--- | :--- | :--- | :--- | :--- |
| **1. Entrada** | `balanceadorAngel` | `192.168.56.11` | Nginx Reverse Proxy (`:80` -> Host `:8080`) | 512 MB |
| **2. Web** | `serverweb1Angel` | `192.168.56.21` | Nginx + Cliente NFS | 512 MB |
| **2. Web** | `serverweb2Angel` | `192.168.56.22` | Nginx + Cliente NFS | 512 MB |
| **3. App/NFS** | `serverNFSAngel` | `192.168.56.23` | PHP 8.2-FPM (`:9000`), NFS Server, WP-CLI | 512 MB |
| **4. Proxy BD** | `proxyBBDDAngel` | `192.168.56.31` | HAProxy TCP (`:3306`) + Stats (`:8404`) | 512 MB |
| **4. Datos** | `serverdatosAngel` | `192.168.56.41` | MariaDB Server + Galera Cluster (Nodo 1) | 1024 MB |
| **4. Datos** | `serverdatos2Angel` | `192.168.56.42` | MariaDB Server + Galera Cluster (Nodo 2) | 1024 MB |
| **4. Datos** | `serverdatos3Angel` | `192.168.56.43` | MariaDB Server + Galera Cluster (Nodo 3) | 1024 MB |

---

## 2. Estructura del Repositorio

```text
Proyecto_HA-WordPress_Angel/
├── .env.example              # Plantilla de variables de entorno y credenciales
├── .gitignore                # Exclusión de .env, caché de Vagrant y archivos temporales
├── Vagrantfile               # Definición de las 8 máquinas virtuales y redes privadas
├── README.md                 # Documentación del proyecto
├── img/                      # Capturas de verificación de cada capa
│   ├── estado_maquinas.PNG
│   ├── cluster_galera.PNG
│   ├── haproxy_bbdd.PNG
│   ├── nfs_phpfpm.PNG
│   ├── montaje_nfs_webs.PNG
│   ├── balanceo_y_logs.PNG
│   └── wordpress_portada.PNG
└── provision/                # Scripts de aprovisionamiento en Bash
    ├── galera.sh             # Instalación y sincronización del clúster MariaDB Galera
    ├── haproxy.sh            # Configuración de HAProxy TCP y comprobación de nodos
    ├── nfs_php.sh            # Configuración de PHP-FPM remoto, NFS y despliegue WP-CLI
    ├── web.sh                # Montaje NFS y configuración de Nginx FastCGI remoto
    └── lb.sh                 # Balanceo HTTP, cabeceras proxy y logs personalizados
```

---

## 3. Guía de Despliegue Rápido

### Requisitos Previos
* **VirtualBox** (7.0 o superior)
* **Vagrant** (2.4 o superior)
* **Hardware recomendado:** Al menos 8 GB de RAM libres (el clúster completo consume unos 5,5 GB).

### Pasos de Ejecución

1. **Clonar el repositorio:**
   ```bash
   git clone <URL_DE_TU_REPOSITORIO>
   cd Proyecto_HA-WordPress_Angel
   ```

2. **Preparar el archivo de variables de entorno:**
   ```bash
   cp .env.example .env
   ```
   *(Opcionalmente, editar `.env` para personalizar contraseñas o nombres de usuario).*

3. **Levantar y aprovisionar las 8 máquinas virtuales:**
   ```bash
   vagrant up
   ```
   *(El `Vagrantfile` arranca primero los 3 nodos Galera, luego HAProxy, después el servidor NFS/PHP-FPM con la instalación automática de WordPress, los dos servidores web y por último el balanceador).*

4. **Acceder a la aplicación:**
   * **Portal público:** `http://localhost:8080`
   * **Panel de administración:** `http://localhost:8080/wp-admin`
   * **Estadísticas HAProxy (desde red interna):** `http://192.168.56.31:8404/stats`

---

## 4. Decisiones Técnicas y Medidas de Seguridad

* **Aislamiento de Red y Puertos:** Las 8 máquinas operan en una red privada (`192.168.56.0/24`). Únicamente `balanceadorAngel` expone el puerto `80` hacia el puerto `8080` del anfitrión.
* **Gestión de Credenciales:** Ninguna contraseña está escrita directamente en los scripts de aprovisionamiento; todas se cargan desde `.env` (excluido de Git mediante `.gitignore`).
* **Seguridad en PHP-FPM Remoto:** El servicio `php8.2-fpm` escucha en `192.168.56.23:9000` restringido mediante `listen.allowed_clients = 192.168.56.21,192.168.56.22` y reglas de cortafuegos `ufw`.
* **Seguridad en NFS:** El directorio `/var/www/wordpress` se exporta únicamente a las dos IPs de los servidores web con `root_squash` para evitar acceso como root desde los clientes.
* **Control de Acceso en MariaDB:** El usuario de WordPress (`wp_user`) solo tiene permisos de conexión desde la IP de HAProxy (`192.168.56.31`), bloqueando conexiones directas a los nodos de datos.
* **Trazabilidad HTTP y Logs:** El balanceador añade las cabeceras `X-Real-IP`, `X-Forwarded-For` y `X-Backend-Server` para ver qué servidor atiende cada petición y registrar en los servidores web la IP real del cliente.
* **Idempotencia:** Todos los scripts de `provision/` comprueban el estado previo antes de ejecutarse, permitiendo lanzar `vagrant provision` sin duplicar datos ni sobrescribir WordPress.

---

## 5. Verificación y Pruebas de Funcionamiento

### 5.1. Estado de las Máquinas y Aislamiento de Puertos
Se comprueba mediante `vagrant status` y `vagrant port` que las 8 máquinas están activas y solo el balanceador publica puerto al exterior.

![Estado de máquinas y puertos](img/estado_maquinas.PNG)

### 5.2. Sincronización del Clúster MariaDB Galera
Consulta de las variables de estado WSREP en los tres nodos (`serverdatosAngel`, `serverdatos2Angel` y `serverdatos3Angel`), confirmando `wsrep_cluster_size = 3`, `wsrep_cluster_status = Primary` y `wsrep_local_state_comment = Synced`.

![Estado clúster Galera](img/cluster_galera.PNG)

### 5.3. Balanceo TCP en HAProxy y Restricción de Acceso Directo
Al consultar `SELECT @@hostname;` a través de HAProxy (`192.168.56.31`), las conexiones se reparten en *round-robin* entre los tres nodos. Al intentar conectar directamente contra `192.168.56.41`, el acceso es denegado.

![Balanceo HAProxy y seguridad BBDD](img/haproxy_bbdd.PNG)

### 5.4. Configuración de PHP-FPM Remoto y Exportación NFS
Verificación del socket TCP `192.168.56.23:9000` y de las exportaciones activas en `serverNFSAngel` limitadas a los servidores web.

![PHP-FPM y NFS](img/nfs_phpfpm.PNG)

### 5.5. Montaje del Sistema de Archivos Compartido en los Servidores Web
Comprobación mediante `df -h` en `serverweb1Angel` y `serverweb2Angel` de que ambos tienen montado el directorio remoto `/var/www/wordpress`.

![Montaje NFS en webs](img/montaje_nfs_webs.PNG)

### 5.6. Balanceo HTTP, Cabecera Personalizada y Registros de Acceso
Alternancia de la cabecera `X-Backend-Server` entre `serverweb1Angel` y `serverweb2Angel`, junto con el registro del backend elegido en el balanceador y la IP real del cliente en los servidores web.

![Balanceo HTTP y logs](img/balanceo_y_logs.PNG)

### 5.7. Despliegue Final de WordPress
Acceso al sitio web desde el navegador anfitrión (`http://localhost:8080`) con el tema Astra activado y la entrada inicial publicada con WP-CLI.

![Portada WordPress](img/wordpress_portada.PNG)

---

## 6. Vídeo Demostrativo (Screencast)

* **Enlace al vídeo:** [Ver screencast de despliegue y pruebas en Google Drive](https://drive.google.com/file/d/1oaUZvJLDHk6Yk_yH8AujkHPmgZGjffRv/view?usp=sharing)