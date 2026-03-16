# TallerMicroSpringboot

Microframework web en Java construido sin Spring. El proyecto expone endpoints GET con anotaciones propias, sirve archivos estaticos, atiende solicitudes de forma concurrente y realiza apagado elegante para ejecutarse localmente o dentro de Docker en una instancia EC2.

## Resumen del proyecto

El framework implementa un contenedor IoC minimo basado en reflexion:

- `@RestController` marca las clases candidatas a ser registradas.
- `@GetMapping` asocia rutas HTTP con metodos Java.
- `@RequestParam` inyecta parametros de la URL y permite valores por defecto.
- `MicroSpringBoot` levanta el servidor, carga controladores y despacha las peticiones.

La version actual mejora el servidor en dos puntos pedidos en la tarea:

- Concurrencia: cada conexion aceptada por el `ServerSocket` es delegada a un `ExecutorService` de tamano fijo.
- Apagado elegante: al recibir `Ctrl+C` o `docker stop`, el servidor deja de aceptar conexiones nuevas, cierra el `ServerSocket` y espera a que terminen las solicitudes activas.

## Arquitectura

```text
Cliente HTTP
    |
    v
MicroSpringBoot
    |-- accept() en ServerSocket
    |-- pool de hilos (ExecutorService)
    |-- registro de rutas con reflexion
    |
    +--> HelloController
    +--> GreetingController
    |
    +--> static/index.html
```

## Flujo de una peticion

1. El servidor acepta la conexion en el puerto configurado.
2. La solicitud entra al pool de hilos para evitar bloquear nuevas conexiones.
3. Se parsea la linea HTTP y los query params.
4. Si la ruta corresponde a un archivo estatico, se sirve desde recursos empaquetados (`classpath`) o desde `src/main/resources/static` en modo local.
5. Si la ruta corresponde a un metodo anotado con `@GetMapping`, el framework resuelve los parametros y ejecuta el metodo por reflexion.
6. Se devuelve una respuesta HTTP con codigo `200`, `404`, `405` o `500`.

## Diseno de clases

### Nucleo del framework

- `MicroSpringBoot`: servidor HTTP, registro de controladores, despacho de rutas, concurrencia y shutdown hook.
- `RestController`: anotacion de tipo para registrar controladores.
- `GetMapping`: anotacion de metodo para exponer endpoints GET.
- `RequestParam`: anotacion de parametro para inyeccion desde query strings.

### Controladores de ejemplo

- `HelloController`: expone `/`, `/hello` y `/pi`.
- `GreetingController`: expone `/greeting?name=...`.

### Ejemplos de reflexion del curso

El paquete `ejemplos_clase` se conserva como apoyo academico y muestra como usar reflexion para descubrir metodos, invocar clases y ejecutar pruebas simples.

## Estructura del proyecto

```text
src/main/java/lab/tdse/project/homework/
├── MicroSpringBoot.java
├── MicroSpringBootg3.java
├── RestController.java
├── GetMapping.java
├── RequestParam.java
├── HelloController.java
└── GreetingController.java

src/main/resources/static/
├── index.html
└── concurrency.html
```

## Requisitos

- Java 21
- Maven 3.9+
- Docker y Docker Compose para despliegue en contenedor

## Ejecucion local

### Compilar

```bash
mvn clean compile
```

### Ejecutar el servidor

```bash
java -cp target/classes lab.tdse.project.homework.MicroSpringBoot
```

### Variables de entorno soportadas

- `PORT`: puerto HTTP del servidor. Valor por defecto: `8080`.
- `THREAD_POOL_SIZE`: tamano del pool de hilos. Por defecto usa una configuracion basada en el numero de procesadores.

### Endpoints de prueba

- `http://localhost:8080/index.html`
- `http://localhost:8080/`
- `http://localhost:8080/hello`
- `http://localhost:8080/pi`
- `http://localhost:8080/greeting?name=TDSE`

## Pruebas

Las validaciones del comportamiento se realizaron con pruebas funcionales HTTP en local y en EC2:

- Rutas base del framework (`/`, `/hello`, `/greeting`).
- Endpoint de carga controlada (`/slow?ms=...`) para simular solicitudes largas.
- Endpoint de metricas (`/concurrency-metrics`) para verificar actividad concurrente y distribucion por hilo.
- Apagado elegante con `docker stop -t 15` verificando cierre ordenado.

## Docker

Se agregaron dos archivos para el despliegue:

- `Dockerfile`: construye la aplicacion en una etapa Maven y la ejecuta en una imagen ligera con Java 21.
- `docker-compose.yml`: levanta el servicio web y un contenedor MongoDB entregado como base para futuras extensiones.

### Construir la imagen

```bash
docker build -t tallermicrospringboot .
```

### Ejecutar el contenedor

```bash
docker run --rm -p 8087:6000 -e PORT=6000 tallermicrospringboot
```

### Ejecutar con Docker Compose

```bash
docker compose up --build
```

Con la configuracion incluida, la aplicacion queda disponible en:

- `http://localhost:8087/`
- `http://localhost:8087/index.html`

## Despliegue en AWS EC2 con Docker

### 1. Crear la instancia

- Instancia recomendada: `t3.micro`.
- Sistema operativo: Ubuntu 22.04 LTS o Amazon Linux 2023.
- Abrir en el Security Group los puertos `22` y `42000`.

### 2. Instalar Docker en EC2

```bash
sudo apt update
sudo apt install -y docker.io docker-compose-plugin git
sudo systemctl enable docker
sudo systemctl start docker
sudo usermod -aG docker $USER
```

### 3. Clonar el repositorio

```bash
git clone <URL_DEL_REPOSITORIO>
cd TallerMicroSpringboot
```

### 4. Construir y levantar los contenedores

```bash
docker compose up --build -d
```

### 5. Verificar el despliegue

```bash
docker ps
curl http://localhost:42000/hello
curl "http://localhost:42000/greeting?name=AWS"
```

### 6. Apagado elegante

```bash
docker compose down
```

`docker stop` y `docker compose down` envian una senal de terminacion al proceso Java. El shutdown hook implementado en el framework cierra el socket, evita aceptar nuevas conexiones y espera a que los hilos activos terminen.

## Evidencias

Las siguientes capturas en `docs/images/pruebas/` documentan el cumplimiento de los cambios solicitados.

### 1) Prueba funcional del endpoint lento (simulacion de carga)

El endpoint `/slow?ms=1200` responde correctamente y reporta el hilo que atendio la solicitud. Esto permite evidenciar que la peticion fue procesada por un worker del pool y no por un flujo unico bloqueante.

![Prueba endpoint slow](docs/images/pruebas/1.png)

### 2) Evidencia de concurrencia real por metricas

En `/concurrency-metrics` se observan:

- `activeRequests`: solicitudes activas al momento de la lectura.
- `totalRequests`: total acumulado atendido por el servidor.
- `threadPoolSize`: tamano del pool de ejecucion.
- `threads`: lista de hilos y contador de solicitudes por hilo.

La captura muestra varios hilos (`pool-1-thread-1`, `pool-1-thread-2`, `pool-1-thread-3`) participando en la atencion, lo cual confirma procesamiento concurrente.

![Metricas de concurrencia](docs/images/pruebas/2.png)

### 3) Disponibilidad de endpoint de negocio

La respuesta de saludo en la instancia EC2 confirma que la aplicacion publicada sigue resolviendo rutas del controlador correctamente luego de incorporar concurrencia y shutdown.

![Endpoint de saludo en EC2](docs/images/pruebas/3.png)

### 4) Apagado elegante validado en contenedor

En consola se observa el ciclo completo:

- Inicio del servidor y registro de endpoints.
- Atencion de peticiones HTTP.
- Senal de parada (`docker stop`) y ejecucion del shutdown hook.
- Mensajes `Apagando MicroSpringBoot...` y `Shutdown completado.`

Esto demuestra que el servidor deja de aceptar nuevas conexiones y finaliza de forma controlada.

![Evidencia de apagado elegante](docs/images/pruebas/4.png)

### Conclusiones tecnicas de las pruebas

- El servidor maneja solicitudes en paralelo mediante un `ExecutorService`.
- Las metricas exponen de forma verificable la actividad de hilos y el volumen de peticiones.
- El endpoint `/slow` facilita pruebas reproducibles de concurrencia y estres ligero.
- El apagado elegante reduce riesgo de corte abrupto y perdida de solicitudes en curso.

## Entregables cubiertos

- Codigo del proyecto listo para subir a GitHub.
- README con resumen, arquitectura, diseno de clases, instrucciones de construccion de imagenes y despliegue.
- Dockerfile y docker-compose para desplegar en EC2 con Docker.
- Framework actualizado con concurrencia y apagado elegante.
