# Actividad 3.4: «Dockerizar» una web estática y publicarla en Docker Hub (GitHub Actions)

**Módulo:** Despliegue de Aplicaciones Web · **Curso:** 2026/2027 · **Centro:** IES Celia Viñas
**Alumno:** Javi

---

## Enlaces de la práctica

| | |
|---|---|
| **Repositorio de GitHub** | https://github.com/jgaragu1705/actividad3-4-dockerizar-web |
| **Imagen en Docker Hub** | https://hub.docker.com/r/jgaragu1705/nginx-2048 |
| **Aplicación desplegada** | http://54.88.80.45 |

---

## Índice

1. [Objetivo de la práctica](#1-objetivo-de-la-práctica)
2. [Flujo de trabajo](#2-flujo-de-trabajo)
3. [Paso 1: Preparar la instancia EC2](#3-paso-1-preparar-la-instancia-ec2)
4. [Paso 2: Crear el Dockerfile](#4-paso-2-crear-el-dockerfile)
5. [Paso 3: Construir la imagen](#5-paso-3-construir-la-imagen)
6. [Paso 4: Etiquetar la imagen](#6-paso-4-etiquetar-la-imagen)
7. [Paso 5: Publicar la imagen en Docker Hub](#7-paso-5-publicar-la-imagen-en-docker-hub)
8. [Paso 6: Desplegar con Docker Compose](#8-paso-6-desplegar-con-docker-compose)
9. [Paso 7: Publicación automática con GitHub Actions](#9-paso-7-publicación-automática-con-github-actions)
10. [Estructura del repositorio](#10-estructura-del-repositorio)
11. [Conclusión](#11-conclusión)

---

## 1. Objetivo de la práctica

El objetivo es crear una **imagen Docker propia** que contenga el servidor web **Nginx** con la aplicación web estática del juego [2048](https://github.com/josejuansanchez/2048), publicarla en **Docker Hub** y desplegarla en una instancia **EC2 de AWS** con **Docker Compose**.

Además, se configura **GitHub Actions** para que la imagen se construya y se publique **automáticamente** en Docker Hub cada vez que se hace un `push` al repositorio.

---

## 2. Flujo de trabajo

```
 ┌────────────┐   docker build   ┌──────────────┐   docker push   ┌─────────────┐
 │ Dockerfile │ ───────────────► │ Imagen local │ ──────────────► │ Docker Hub  │
 └────────────┘                  └──────────────┘                 └──────┬──────┘
       │                                                                 │
       │ git push                                                        │ docker compose up
       ▼                                                                 ▼
 ┌────────────┐   GitHub Actions (build + push automático)        ┌─────────────┐
 │   GitHub   │ ────────────────────────────────────────────────► │  EC2 (AWS)  │
 └────────────┘           (también publica en Docker Hub)         │  :80 → 2048 │
                                                                  └─────────────┘
```

1. Se escribe el `Dockerfile`.
2. Se construye la imagen, se etiqueta y se sube **a mano** a Docker Hub.
3. En la EC2, Docker Compose **descarga la imagen de Docker Hub** y arranca el contenedor.
4. Con GitHub Actions, cada `push` construye y publica la imagen **automáticamente**.

---

## 3. Paso 1: Preparar la instancia EC2

Se ha usado la instancia EC2 con **Ubuntu Server** de las prácticas anteriores del tema, que ya tenía **Docker** y **Docker Compose** instalados con el script `install_docker.sh` del curso, una **IP elástica** (`54.88.80.45`) y el **puerto 80** abierto en el grupo de seguridad.

Como la práctica anterior (WordPress) también usaba el puerto 80, primero se detuvieron sus contenedores y se creó una carpeta nueva para esta práctica:

```bash
cd ~/wordpress
docker compose down

mkdir ~/nginx-2048
cd ~/nginx-2048
```

---

## 4. Paso 2: Crear el Dockerfile

El `Dockerfile` es la "receta" que usa Docker para construir la imagen:

```dockerfile
# Imagen base: la última versión de Ubuntu
FROM ubuntu:latest

# Actualizamos los repositorios e instalamos nginx (servidor web) y git (para clonar el repo)
# -y para que no pregunte nada y borramos la caché de apt para que la imagen pese menos
RUN apt-get update \
    && apt-get install -y nginx git \
    && rm -rf /var/lib/apt/lists/*

# Borramos la página por defecto de nginx, porque git no puede clonar en una carpeta que no está vacía
RUN rm -rf /var/www/html/*

# Clonamos la web estática del juego 2048 en la carpeta que usa nginx por defecto
RUN git clone https://github.com/josejuansanchez/2048 /var/www/html/

# Indicamos que el contenedor usa el puerto 80
EXPOSE 80

# Arrancamos nginx en primer plano para que el contenedor no se pare
CMD ["nginx", "-g", "daemon off;"]
```

![Dockerfile](images/01-dockerfile.png)

### Explicación de cada instrucción

| Instrucción | Qué hace | Requisito del enunciado |
|---|---|---|
| `FROM ubuntu:latest` | Usa como base la última versión de Ubuntu. | Imagen base: última versión de Ubuntu. |
| `RUN apt-get update && apt-get install -y nginx git` | Instala **Nginx** (servidor web) y **Git** (para poder clonar el repositorio). Al final se borra la caché de `apt` para que la imagen ocupe menos. | Instalar el software necesario para clonar el repositorio. |
| `RUN rm -rf /var/www/html/*` | Borra la página de bienvenida que trae Nginx. `git clone` falla si la carpeta de destino no está vacía. | — |
| `RUN git clone ... /var/www/html/` | Descarga el juego 2048 en `/var/www/html/`, la carpeta que Nginx sirve por defecto. | Clonar el repositorio en `/var/www/html/`. |
| `EXPOSE 80` | Indica que el contenedor escucha en el puerto 80. Es informativo: el mapeo real se hace en el `compose.yaml`. | Usar el puerto 80. |
| `CMD ["nginx", "-g", "daemon off;"]` | Comando que se ejecuta al arrancar el contenedor. | Usar ese `CMD` exacto. |

> **¿Por qué `daemon off;`?** Un contenedor sigue vivo **solo mientras su proceso principal está en marcha**. Por defecto Nginx se ejecuta como *demonio* (en segundo plano): el proceso que lanzamos termina enseguida y el contenedor se pararía. Con `daemon off;` Nginx se queda en **primer plano** y el contenedor sigue funcionando.

> **Las instrucciones `apt-get update` e `install` van en el mismo `RUN`** unidas con `&&`. Así se crea una sola capa, y nunca se usa una lista de paquetes antigua guardada en la caché de una capa anterior.

---

## 5. Paso 3: Construir la imagen

```bash
docker build -t nginx-2048 .
```

- `-t nginx-2048`: le pone nombre a la imagen.
- `.`: el *contexto* de construcción es la carpeta actual, que es donde está el `Dockerfile`.

![docker build](images/02-docker-build.png)

En la captura los pasos aparecen como **`CACHED`**: es una construcción repetida y Docker **reutiliza las capas** que ya había creado antes, porque ni el `Dockerfile` ni la imagen base han cambiado. La primera vez la construcción tardó unos 30 segundos, sobre todo por la instalación de paquetes con `apt-get`.

---

## 6. Paso 4: Etiquetar la imagen

Para publicar una imagen en Docker Hub, su nombre tiene que empezar por el **nombre de usuario** de Docker Hub. Se le asignan dos etiquetas: **`1.0`** (versión concreta) y **`latest`** (última versión):

```bash
docker tag nginx-2048 jgaragu1705/nginx-2048:1.0
docker tag nginx-2048 jgaragu1705/nginx-2048:latest
docker images | grep nginx-2048
```

![Imágenes etiquetadas](images/03-docker-images.png)

Las tres entradas tienen **el mismo ID**: `docker tag` no copia la imagen, solo le añade otro nombre.

---

## 7. Paso 5: Publicar la imagen en Docker Hub

### Token de acceso

La cuenta de Docker Hub está vinculada a GitHub y no tiene contraseña propia, así que se ha creado un **Personal Access Token** en *Docker Hub → Account settings → Personal access tokens* con permisos **Read & Write**. Hace falta permiso de **escritura** para poder subir imágenes; un token de solo lectura daría error en el `push`. Este mismo token se usa después en GitHub Actions.

```bash
docker login -u jgaragu1705
# Password: (se pega el token)
```

### Subida de las dos etiquetas

```bash
docker push jgaragu1705/nginx-2048:1.0
docker push jgaragu1705/nginx-2048:latest
```

![docker push](images/04-docker-push.png)

Docker sube la imagen **por capas**. Las capas que ya existen en Docker Hub no se vuelven a subir (`Layer already exists`), y las de la imagen base de Ubuntu se enlazan directamente (`Mounted from library/ubuntu`). Por eso la segunda subida es casi instantánea.

En Docker Hub aparecen las etiquetas `1.0` y `latest`, además de la que publica automáticamente GitHub Actions con el código del commit ([apartado 9](#9-paso-7-publicación-automática-con-github-actions)):

![Etiquetas en Docker Hub](images/05-dockerhub-tags.png)

---

## 8. Paso 6: Desplegar con Docker Compose

### compose.yaml

```yaml
services:
  web:
    # Imagen publicada en Docker Hub con mi usuario y una etiqueta concreta (no se construye con build)
    image: jgaragu1705/nginx-2048:1.0
    # El puerto 80 de la máquina va al puerto 80 del contenedor (nginx)
    ports:
      - 80:80
    # Si el contenedor se para de forma inesperada, Docker lo vuelve a arrancar
    restart: always
```

![compose.yaml](images/06-compose-yaml.png)

| Opción | Explicación | Requisito del enunciado |
|---|---|---|
| `image: jgaragu1705/nginx-2048:1.0` | Usa la imagen **publicada en Docker Hub**, con el usuario y una **etiqueta concreta**. No se usa `build`. | Usar la imagen de Docker Hub con una etiqueta concreta. |
| `ports: - 80:80` | El puerto 80 de la EC2 se mapea al puerto 80 del contenedor. | Mapear el puerto 80 del contenedor al 80 de la máquina. |
| `restart: always` | Si el contenedor se para de forma inesperada, o se reinicia la instancia, Docker lo vuelve a arrancar. | Usar una política de reinicio. |

### Despliegue

Para demostrar que la imagen se descarga **desde Docker Hub** y no se usa la construida en local, primero se borraron las imágenes locales:

```bash
docker rmi nginx-2048 jgaragu1705/nginx-2048:1.0 jgaragu1705/nginx-2048:latest
docker compose up -d
```

En la salida de `docker compose up -d` aparece `Image jgaragu1705/nginx-2048:1.0 Pulled`, es decir, la imagen se descargó de Docker Hub.

Estado del contenedor:

```bash
docker compose ps
```

![docker compose ps](images/07-docker-compose-ps.png)

### Comprobación en el navegador

Accediendo a la IP pública de la instancia, **http://54.88.80.45**, se puede jugar al 2048:

![2048 en el navegador](images/08-2048-navegador.png)

Además, se comprobó que al **detener y volver a arrancar la instancia EC2**, el contenedor vuelve a funcionar solo gracias a `restart: always`, sin necesidad de ejecutar `docker compose up -d` otra vez.

---

## 9. Paso 7: Publicación automática con GitHub Actions

**GitHub Actions** es el sistema de integración y entrega continua (CI/CD) de GitHub. Permite ejecutar tareas automáticamente cuando pasa algo en el repositorio, por ejemplo un `push`. En esta práctica se usa para que, cada vez que se sube un cambio a `main`, GitHub **construya la imagen con el `Dockerfile` y la publique en Docker Hub** sin hacer nada a mano.

### Secrets del repositorio

El workflow necesita iniciar sesión en Docker Hub, pero el repositorio es público y no se pueden escribir las credenciales en el archivo. Por eso se guardan como **secrets** en *Settings → Secrets and variables → Actions*:

| Secret | Valor |
|---|---|
| `DOCKERHUB_USERNAME` | Usuario de Docker Hub (`jgaragu1705`). |
| `DOCKERHUB_TOKEN` | Token de acceso de Docker Hub con permisos de lectura y escritura. |

Los secrets están **cifrados**: una vez guardados nadie puede ver su valor, ni siquiera el propietario del repositorio, y GitHub los oculta en los logs.

![Secrets del repositorio](images/09-github-secrets.png)

### Workflow

Archivo `.github/workflows/publish-docker-image.yml`:

```yaml
# Nombre del workflow (es el que sale en la pestaña Actions de GitHub)
name: Publicar imagen en Docker Hub

# Se ejecuta cada vez que hago push a la rama main
# (workflow_dispatch añade un botón para lanzarlo a mano desde GitHub)
on:
  push:
    branches:
      - main
  workflow_dispatch:

jobs:
  publicar:
    # Máquina virtual de GitHub donde se ejecutan los pasos
    runs-on: ubuntu-latest

    steps:
      # 1. Descarga el código del repositorio (para tener el Dockerfile)
      - name: Descargar el repositorio
        uses: actions/checkout@v5

      # 2. Inicia sesión en Docker Hub con los secrets del repositorio
      - name: Iniciar sesión en Docker Hub
        uses: docker/login-action@v4
        with:
          username: ${{ secrets.DOCKERHUB_USERNAME }}
          password: ${{ secrets.DOCKERHUB_TOKEN }}

      # 3. Prepara Buildx, la herramienta de Docker para construir imágenes
      - name: Configurar Docker Buildx
        uses: docker/setup-buildx-action@v4

      # 4. Construye la imagen con el Dockerfile y la sube a Docker Hub
      #    latest = la última versión / el sha = el commit exacto con el que se creó
      - name: Construir y publicar la imagen
        uses: docker/build-push-action@v7
        with:
          context: .
          push: true
          tags: |
            ${{ secrets.DOCKERHUB_USERNAME }}/nginx-2048:latest
            ${{ secrets.DOCKERHUB_USERNAME }}/nginx-2048:${{ github.sha }}
```

![Workflow](images/10-workflow.png)

#### Explicación

- **`on`**: el workflow se ejecuta con cada `push` a la rama `main`. Con `workflow_dispatch` también se puede lanzar a mano desde la pestaña *Actions*.
- **`runs-on: ubuntu-latest`**: GitHub crea una máquina virtual con Ubuntu (con Docker ya instalado) para ejecutar los pasos.
- **`actions/checkout`**: descarga el código del repositorio en esa máquina, para tener el `Dockerfile`.
- **`docker/login-action`**: inicia sesión en Docker Hub usando los **secrets**.
- **`docker/setup-buildx-action`**: prepara **Buildx**, el constructor de imágenes de Docker.
- **`docker/build-push-action`**: construye la imagen con el `Dockerfile` (`context: .`) y la sube (`push: true`) con dos etiquetas:
  - **`latest`**: siempre apunta a la última versión publicada.
  - **`${{ github.sha }}`**: el identificador del commit. Así cada imagen queda asociada al commit exacto con el que se construyó, y se puede saber qué código lleva o volver a una versión anterior.

### Ejecución

Al hacer `push` del workflow, GitHub lo ejecutó automáticamente. Terminó con estado **Success** en menos de un minuto:

![Ejecución de GitHub Actions](images/11-github-actions.png)

En la pestaña de etiquetas de Docker Hub aparece la nueva etiqueta con el código del commit, junto a `latest` actualizada ([captura del apartado 7](#7-paso-5-publicar-la-imagen-en-docker-hub)).

---

## 10. Estructura del repositorio

```
actividad3-4-dockerizar-web/
├── .github/
│   └── workflows/
│       └── publish-docker-image.yml   # Workflow de GitHub Actions
├── Dockerfile                         # Receta de la imagen (Ubuntu + Nginx + 2048)
├── compose.yaml                       # Despliegue con la imagen de Docker Hub
├── README.md                          # Este documento técnico
└── images/                            # Capturas de pantalla
```

---

## 11. Conclusión

Con esta práctica se ha visto el ciclo completo de una imagen Docker propia:

1. **Crearla** con un `Dockerfile`.
2. **Construirla y etiquetarla** con `docker build` y `docker tag`.
3. **Publicarla** en un registro público (Docker Hub) con `docker push`.
4. **Desplegarla** en un servidor con Docker Compose, descargándola del registro, sin necesidad de tener el código ni el `Dockerfile` en el servidor.
5. **Automatizar** su publicación con GitHub Actions, de forma que cualquier cambio en el repositorio genera y publica una nueva versión de la imagen sin intervención manual.

La ventaja principal es que la aplicación queda **empaquetada con todo lo que necesita**, así que se puede desplegar igual en cualquier máquina que tenga Docker con un solo `docker compose up -d`.