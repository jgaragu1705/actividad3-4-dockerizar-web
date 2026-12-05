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
