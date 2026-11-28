<p align="center">
  <img src="frontend/src/assets/logo.png" alt="MeDiTurno" width="160">
</p>

<h1 align="center">MeDiTurno</h1>

Sistema online de reserva de órdenes de consulta para una institución de asistencia médica. Lo usan cuatro perfiles: paciente, funcionario, médico y administrador.

Este repositorio contiene el backend, la web y la app móvil del paciente. Los casos de uso CU-1 a CU-47 están implementados; CU-3 y CU-4 (cambio y recuperación de contraseña) se resuelven directamente con Firebase desde el frontend y la app móvil. Para entender cómo está organizado el código y cómo se desarrolla, ver [`CLAUDE.md`](CLAUDE.md). Para el flujo de trabajo con Git, ver [`GUIA_TRABAJO_EQUIPO.md`](GUIA_TRABAJO_EQUIPO.md).

| Parte | Tecnología |
|---|---|
| `backend/` | Spring Boot 4 · Java 17 · Maven · PostgreSQL |
| `frontend/` | React 19 · Vite · React Router |
| `mobile/` | Aplicación móvil del paciente · React Native · Expo (Expo Router) · Firebase (ver [`mobile/README.md`](mobile/README.md)) |
| `compose.yml` | Levanta PostgreSQL, backend y frontend con Podman |

## Requisitos

| Herramienta | Versión | Para qué |
|---|---|---|
| Git | cualquiera reciente | clonar y subir cambios |
| Podman | versión reciente (con `podman compose`) | levantar el proyecto en contenedores y la base de datos |
| JDK | 17 o superior | solo para desarrollar el backend sin contenedores |
| Node.js y npm | Node 20.19 o superior (lo exige Vite 8) | solo para desarrollar el frontend sin contenedores, y la app móvil |

- **Windows:** instalar **Podman Desktop** y crear/iniciar la máquina de Podman desde la aplicación (o con `podman machine init` y `podman machine start`).
- **Fedora:** Podman ya funciona sin permisos de administrador (rootless).
- No hace falta instalar Maven: el proyecto trae `mvnw` (Maven Wrapper), que lo descarga solo.

## Arrancar el proyecto desde cero

### 1. Clonar el repositorio

```bash
git clone https://github.com/ivanpf/MeDiTurno.git
cd MeDiTurno
```

### 2. Variables de entorno (opcional)

Los valores por defecto sirven para desarrollo local, así que este paso solo hace falta si se quieren cambiar:

```bash
cp .env.example .env
```

En PowerShell:

```powershell
Copy-Item .env.example .env
```

### 3. Configurar Firebase

El inicio de sesión usa Firebase Authentication y casi todo ya viene configurado (datos públicos en `compose.yml`, usuarios de prueba cargados solos). Solo falta **copiar la clave de servicio** que te pasa el equipo a `secrets/firebase-clave.json` (la carpeta `secrets/` no se sube a Git). Los usuarios y contraseñas de prueba están en la sección *Autenticación (Firebase)* de [`CLAUDE.md`](CLAUDE.md).

### 4. Levantar todo en contenedores

```bash
podman compose up -d --build
```

La primera vez tarda varios minutos (descarga imágenes y compila el backend y el frontend).

### 5. Comprobar que funciona

| Qué | Dirección | Qué se debe ver |
|---|---|---|
| Frontend | http://localhost:3000 | la pantalla de inicio de sesión |
| Backend | http://localhost:8080/api/health | `{"estado":"ok"}` |
| PostgreSQL | `localhost:5432` | (para clientes de base de datos) |
| Correos de desarrollo (Mailpit) | http://localhost:8025 | los correos que manda el backend (por ejemplo, los avisos de suspensión de un turno) |

Para **iniciar sesión** hay que usar uno de los usuarios de prueba (por ejemplo `admin@mediturno.com` / `admin123`; lista en *Autenticación (Firebase)* de [`CLAUDE.md`](CLAUDE.md)). El menú de cada rol muestra solo sus pantallas. Con los datos de prueba (se cargan solos) hay turnos, reservas, historia clínica y cartelera para recorrer todos los casos de uso.

Solo los endpoints heredados de CU-3 y CU-4 (`POST /api/auth/contrasena` y `/api/auth/recuperacion/**`) responden `501 Funcionalidad pendiente de implementar`. Es lo esperado: ninguna pantalla los llama, porque ambos casos de uso se hacen directamente con Firebase.

### Comandos útiles

```bash
podman compose logs -f          # seguir los logs
podman compose ps               # ver el estado de los servicios
podman compose down             # detener sin borrar datos
podman compose down -v          # detener y BORRAR la base de datos local
```

## Desarrollar sin reconstruir imágenes

Es la forma cómoda de trabajar: el frontend se recarga solo al guardar. Se usan tres terminales.

**Terminal 1: solo la base de datos**

```bash
podman compose up -d postgres
```

**Terminal 2: backend** (conecta a PostgreSQL publicado en la máquina)

```bash
cd backend
DB_HOST=localhost ./mvnw spring-boot:run
```

En PowerShell:

```powershell
cd backend
$env:DB_HOST = "localhost"
.\mvnw.cmd spring-boot:run
```

**Terminal 3: frontend**

```bash
cd frontend
npm install
npm run dev
```

Abrir la dirección que muestra Vite (normalmente http://localhost:5173). Las llamadas a `/api` se redirigen al backend en el puerto 8080.

- **Frontend:** al guardar un archivo se actualiza solo. Solo hay que reiniciar `npm run dev` si cambian `package.json` o `vite.config.js`.
- **Backend:** los cambios en Java requieren reiniciar `spring-boot:run`.

### Probar, revisar y compilar

```bash
cd backend && ./mvnw test        # tests del backend (la primera vez descargan un PostgreSQL embebido, hace falta internet)
cd frontend && npm run lint      # revisión de código del frontend
cd frontend && npm run build     # compilación del frontend
```

## Estructura del proyecto

```
backend/src/main/java/com/mediturno/backend/   código del backend, por funcionalidad
frontend/src/                                  código del frontend
mobile/                                        app móvil del paciente (Expo; ver mobile/README.md)
compose.yml                                    servicios de Podman
.env.example                                   variables de entorno de ejemplo
CLAUDE.md                                      guía de desarrollo (arquitectura, convenciones, recetas)
GUIA_TRABAJO_EQUIPO.md                         flujo de trabajo con Git, ramas y Pull Requests
```

### Backend

Cada paquete tiene su servicio (con los métodos del Documento de diseño), su controlador (con los endpoints de los diagramas de secuencia) y una carpeta `dto`:

| Paquete | Servicio | Casos de uso |
|---|---|---|
| `auth` | `AuthService` | CU-1, CU-2, CU-3, CU-4 |
| `pacientes` | `PacienteService` | CU-5, CU-7, CU-31, CU-32, CU-33, CU-44 |
| `usuarios` | `UsuarioInternoService`, `PerfilService`, `MedicoService` | CU-5, CU-34, CU-35, CU-36, CU-45, CU-46 y la lista de médicos |
| `especialidades` | `EspecialidadService` | CU-28, CU-29, CU-30, CU-43 |
| `consultorios` | `ConsultorioService` | CU-37, CU-38, CU-39, CU-47 |
| `turnos` | `TurnoSemanalService` | CU-12, CU-13, CU-14, CU-20 y las fechas disponibles de CU-8 |
| `reservas` | `ReservaService` | CU-8, CU-9, CU-10, CU-15, CU-19 |
| `ordenes` | `OrdenService` | CU-16 |
| `consultas` | `ConsultaService` | CU-11, CU-21, CU-22, CU-23, CU-26 |
| `pases` | `PaseService` | CU-24, CU-25, CU-27 |
| `anuncios` | `AnuncioService` | CU-6, CU-17, CU-18 |
| `notificaciones` | `NotificacionService`, `EmailService`, `PushNotificationService` | avisos por correo, push y en la aplicación |
| `estadisticas` | `EstadisticaService` | CU-40, CU-41, CU-42 |
| `documentos` | `DocumentosService` | PDF de la orden (CU-16) |
| `common` | | CORS, reloj de la aplicación, formato de errores, seguridad (filtro de sesión y roles), búsqueda y carga de CSV, tareas programadas, DTOs compartidos y `/api/health` |

### Frontend

Cada caso de uso tiene su pantalla (`features/<área>/...Page.jsx`) y su opción en el menú lateral del rol. Las pantallas y el menú se definen en `frontend/src/routes.jsx`.

Donde el Documento de diseño une casos de uso en una sola pantalla (CU-13 con CU-20, CU-15 con CU-16) hay una sola opción. CU-9 y CU-10 también comparten pantalla ("Mis reservas").

### App móvil

`mobile/` es la app del paciente (Android), hecha con React Native y Expo. Cubre inicio de sesión, registro, recuperación de acceso, cartelera, perfil, cambio de contraseña, reservar consulta (CU-8), mis reservas (CU-9 y CU-10) e historia clínica (CU-11), y recibe avisos push. Usa el mismo backend y los mismos usuarios de prueba (por ejemplo `paciente@mediturno.com`). No funciona en Expo Go: hace falta un development build. Cómo compilarla y ejecutarla: [`mobile/README.md`](mobile/README.md).

## Variables de entorno

| Variable | Valor por defecto | Quién la usa |
|---|---|---|
| `POSTGRES_USER` | `mediturno` | PostgreSQL y backend |
| `POSTGRES_PASSWORD` | `mediturno123` | PostgreSQL y backend |
| `POSTGRES_DB` | `mediturno_db` | PostgreSQL y backend |
| `DB_HOST` | `postgres` (nombre del contenedor) | backend; usar `localhost` si corre fuera de contenedores |
| `VITE_FIREBASE_API_KEY`, `VITE_FIREBASE_AUTH_DOMAIN`, `VITE_FIREBASE_PROJECT_ID`, `VITE_FIREBASE_APP_ID` | las del proyecto de Firebase de MeDiTurno | frontend (datos públicos de Firebase); se leen del `.env` de la raíz |
| `FIREBASE_CREDENCIALES` | `../secrets/firebase-clave.json` (en contenedores, `/secrets/firebase-clave.json`) | backend; ruta de la clave de servicio |

### Correo (avisos a los pacientes)

Por defecto el backend manda los correos a **Mailpit** (http://localhost:8025): se leen ahí y no salen a ningún destinatario, así que no hace falta configurar nada para desarrollar.

Para que los correos lleguen de verdad (por ejemplo, a una dirección de Gmail), hay que **sumar las variables `MAIL_*` al `.env`** de la raíz. Los valores reales **no están en el repositorio**: pedirlos por privado, igual que la clave de Firebase. Los nombres de las variables están en `.env.example`.

Los valores de `.env.example` sirven **únicamente para desarrollo local**. `.env` está ignorado por Git: no subir credenciales reales ni usar estas en producción.

## Base de datos

PostgreSQL arranca vacío. **Las tablas las crea el propio backend al iniciar**, con migraciones de Flyway (scripts SQL en `backend/src/main/resources/db/migration/`). No hay que ejecutar nada a mano.

- El backend necesita que PostgreSQL esté disponible para arrancar.
- **Datos de prueba:** con Podman se cargan solos al levantar con la base vacía (usuarios de cada rol, turnos, reservas, historia clínica, etc.). Qué contienen y cómo recargarlos: sección *Datos de prueba* de [`CLAUDE.md`](CLAUDE.md). Si corre el backend fuera de contenedores, active el perfil `dev` con la variable `SPRING_PROFILES_ACTIVE=dev`.
- Para empezar con la base desde cero (se pierden los datos locales): `podman compose down -v` y volver a levantar.
- Cómo cambiar la base y las reglas de las migraciones: ver la sección *Base de datos y migraciones* de [`CLAUDE.md`](CLAUDE.md).

## Despliegue en la nube (Cloud Run + Supabase)

La demo corre en **Google Cloud Run** (región `southamerica-east1`) con la base en **Supabase** (PostgreSQL). Son dos servicios, construidos con los mismos `Containerfile` que usa compose:

| Servicio | Imagen | Configuración |
|---|---|---|
| `mediturno-api` | `backend/` | puerto 8080, 1 CPU, 1 GiB, **mínimo y máximo 1 instancia**, facturación basada en instancias, aumento de CPU al inicio |
| `mediturno-web` | `frontend/` | puerto 80, 512 MiB, mínimo 0 instancias, variable `BACKEND_URL` |

- **Por qué la API tiene siempre una instancia, y solo una:** las tareas programadas (ocurrencias, vencimientos, recordatorios) corren dentro del backend; si la instancia se apaga no corren, y con dos los recordatorios podrían duplicarse (ver *Tareas programadas* en `CLAUDE.md`).
- **La web le pasa `/api` a la API** con Nginx: `frontend/nginx.conf.template` usa `BACKEND_URL`. En compose vale `http://backend:8080` (lo define el `Containerfile`); en Cloud Run es la URL del servicio de la API, sin `/api` ni barra final (`https://mediturno-api-xxxx.southamerica-east1.run.app`).
- **Variables de la API** (las mismas de la tabla de arriba): `DB_HOST`, `DB_PORT` (`5432`), `DB_NAME` (`postgres`) y `DB_USER` salen de Supabase → *Connect* → **Session pooler** (no el *Transaction pooler*, que rompe las consultas preparadas). Además `FIREBASE_CREDENCIALES=/secrets/firebase-clave.json`, `SPRING_PROFILES_ACTIVE=dev` (carga los datos de prueba), `SPRING_JPA_SHOW_SQL=false` y las `MAIL_*` (Gmail: `smtp.gmail.com`, puerto 587, con una contraseña de aplicación).
- **Secretos** (Secret Manager, nunca en el repositorio): `db-clave` (contraseña de la base) y `mail-clave` como variables `DB_PASSWORD` y `MAIL_CLAVE`, y `firebase-clave` montado como archivo en `/secrets/firebase-clave.json`. Los lee la cuenta de servicio del servicio, con el rol *Secret Manager Secret Accessor*.
- **Supabase:** crear el proyecto en la región **São Paulo** (junto a Cloud Run) y desactivar la *Data API*: las tablas no tienen RLS.
- **Firebase:** agregar el dominio de la web (`mediturno-web-xxxx.run.app`) en *Authentication → Settings → Authorized domains*; sin eso no funciona el inicio de sesión con Google.
- **App móvil:** compilar con `EXPO_PUBLIC_API_URL` apuntando a la API (`https://mediturno-api-xxxx.southamerica-east1.run.app/api`); sin ella usa el backend local.
- **Recargar los datos de prueba** (las fechas son relativas al día de carga): en Supabase, `DROP SCHEMA public CASCADE; CREATE SCHEMA public;` y reiniciar la API con una revisión nueva (por ejemplo, `gcloud run services update mediturno-api --region southamerica-east1 --update-env-vars RECARGA=<fecha>`).

Construir y subir una imagen (Artifact Registry, repositorio `mediturno`):

```powershell
$REGISTRO = "southamerica-east1-docker.pkg.dev/<id-del-proyecto>/mediturno"
gcloud auth print-access-token | podman login -u oauth2accesstoken --password-stdin southamerica-east1-docker.pkg.dev
podman build -t "$REGISTRO/api:v1" backend; podman push "$REGISTRO/api:v1"
podman build -t "$REGISTRO/web:v1" frontend; podman push "$REGISTRO/web:v1"
```

La imagen de la web no lleva la URL de la API (se pasa al desplegar con `BACKEND_URL`). Sí lleva los datos públicos de Firebase: el `Containerfile` trae los del proyecto de MeDiTurno por defecto, y para otro proyecto se pasan con `--build-arg VITE_FIREBASE_...=...`.

## Problemas frecuentes

**`Cannot connect to Podman`**

La máquina de Podman está detenida. En Windows, iniciarla desde Podman Desktop o con:

```bash
podman machine start
```

**El backend no conecta a la base de datos**

Revisar que PostgreSQL esté listo y reiniciar el backend:

```bash
podman compose ps
podman compose logs postgres
podman restart backend
```

**Puerto ocupado**

Cambiar el puerto del lado izquierdo en `compose.yml` (por ejemplo `"3001:80"`) y levantar de nuevo el servicio. Si es Vite (`npm run dev`), muestra automáticamente otro puerto.

**El backend no arranca y el error dice `Schema-validation: missing column ...` o `missing table ...`**

Una entidad no coincide con su tabla. Falta la migración correspondiente o está mal escrita. Ver *Base de datos y migraciones* en `CLAUDE.md`.

**El backend no arranca y el error dice `Migration checksum mismatch`**

Alguien editó una migración que ya se había ejecutado en tu base local. Si solo pasó en tu máquina, reiniciá la base con `podman compose down -v`. Las migraciones ya integradas en `main` no se editan: el cambio va en un script nuevo.

**El backend responde `501`**

No es un error: solo pasa con los endpoints heredados de CU-3 y CU-4, que la web y la app móvil no usan (cambian y recuperan la contraseña directamente con Firebase).

**En Linux, `./mvnw: Permission denied`**

```bash
chmod +x backend/mvnw
```

**Hay que reiniciar la base de datos desde cero**

Elimina todos los datos locales de PostgreSQL:

```bash
podman compose down -v
```
