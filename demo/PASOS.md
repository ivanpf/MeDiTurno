# Pasos de la demo de MeDiTurno

Los datos (nombres, cédulas, correos) se eligen en el momento: no hay datos fijos. Lo que importa es el orden y que los
datos de un paso se reutilicen en los siguientes (por ejemplo, el paciente que da de alta el administrador es el que
después se registra en la app).

**Antes de empezar:** ver `INSTRUCCIONES.md` (base cargada, Firebase limpio, backend, web y celular funcionando).

## Quién hace qué

Son tres puestos. Cada bloque queda completo en una sola voz, para no ir y venir entre quienes hablan:

- **Iván (habla):** bloques 1 y 3. Administrador y funcionario.
- **Facundo (habla):** bloque 2. Paciente y médico.
- **Juan (muestra):** maneja la web y el celular espejado (`demo.bat`, scrcpy). No habla.

Perfiles que tiene que dejar abiertos Juan, en el orden en que los usa: administrador, funcionario, celular,
funcionario, médico, celular, funcionario y administrador.

## Bloque 1 · Iván

| Paso | Dónde | Qué se muestra |
|---|---|---|
| 0 | — | Introducción y arquitectura |
| 1 | Web · administrador | Pantalla de inicio de sesión e ingreso |
| 2 | Web · administrador | Alta de una especialidad nueva |
| 3 | Web · administrador | Alta masiva de consultorios con `demo/consultorios-demo.csv`: previsualizar, importar y filtrar el listado por «Demo» |
| 4 | Web · administrador | Alta de un médico con la especialidad nueva. Le llega un correo con su contraseña temporal (se muestra la bandeja) |
| 5 | Web · administrador | Modificar al médico y volver al listado de usuarios: los datos ya están actualizados |
| 6 | Web · administrador | Alta de un paciente en el padrón |
| 7 | Web · funcionario | Alta de un turno para el médico nuevo, con su especialidad y uno de los consultorios nuevos. **Hoy, empezando una hora después de la hora de la demo.** Se ve en «Turnos semanales» |
| 8 | Web · funcionario | Cartelera: mostrar la normal, publicar 2 anuncios, verlos, eliminar uno y comprobar que ya no está |

## Bloque 2 · Facundo

| Paso | Dónde | Qué se muestra |
|---|---|---|
| 9 | Celular · paciente | Registro con los datos del padrón: primero con la **cédula incorrecta** (no deja crear la cuenta) y después con la correcta. Inicio de sesión |
| 10 | Celular · paciente | Cartelera: aparece el anuncio que quedó |
| 11 | Celular · paciente | Reservar en el turno del médico nuevo y una segunda reserva en un turno que ya existe, de otro médico y otra especialidad. Llegan los avisos de «Reserva confirmada» |
| 12 | Web · funcionario | Consulta de reserva: poner el número de la reserva del médico nuevo, emitir la orden, abrir el PDF y enviarla por correo (se muestra la bandeja) |
| 13 | Web · médico nuevo | Iniciar sesión con la contraseña que llegó por correo. En «Mis pacientes», ver la orden y su estado y abrir la historia clínica (vacía). Registrar la consulta con sus datos y emitir un pase |
| 14 | Web · médico nuevo | «Historial de atenciones»: la consulta figura como registrada y se ven sus datos. «Pases emitidos»: aparece el pase |
| 15 | Celular · paciente | Llega el aviso de que hay información nueva en su historia clínica (y el correo). Menú «Historia clínica»: se ven los datos de la consulta |

## Bloque 3 · Iván

| Paso | Dónde | Qué se muestra |
|---|---|---|
| 16 | Web · funcionario | Suspender el turno de la segunda reserva. Al paciente le llega el aviso en el celular (también la campanita y el correo) |
| 17 | Celular · paciente | Mis reservas: una atendida y la otra anulada |
| 18 | Web · administrador | Los tres módulos de estadísticas: reservas por especialidad, turnos más demandados y ocupación de turnos. Cierre |

## Notas puntuales

- **Paso 4:** el correo con la contraseña temporal llega a la casilla configurada en `MAIL_*` (Gmail, o Mailpit en
  http://localhost:8025 si no se configuró un SMTP). El correo del médico y el del paciente tienen que ser distintos y
  no estar ya registrados en Firebase (por eso se limpia antes). Sirven alias del mismo correo, como `nombre+medico@gmail.com`.
- **Paso 7:** el turno tiene que ser **del día de la demo** y empezar dentro de la hora siguiente, porque la orden (paso 12)
  solo se emite desde una hora antes de que empieza el turno hasta que termina. Elegir un turno corto: no puede pasar de
  medianoche.
- **Paso 8:** la cartelera de novedades la ve cualquier perfil, así que todo se verifica en la web con el funcionario, sin
  volver al celular hasta el paso 10.
- **Paso 9:** la cédula y el correo tienen que coincidir con los del padrón (paso 6). Con la cédula mal, el sistema
  responde con un mensaje genérico, para no revelar qué datos existen. Al iniciar sesión hay que aceptar las
  notificaciones: sin eso no llegan los avisos. Escribir en el celular es lento, así que conviene tener los datos copiados.
- **Paso 11:** la segunda reserva se hace en un turno que ya existe y que luego se suspende (paso 16); no tiene que ser el
  turno del médico nuevo. Si la especialidad exige pase, el paciente no puede reservar: elegir una que no lo exija. Al
  suspender, conviene que la suspensión cubra solo la fecha reservada (temporal y corta): así no se anulan más reservas de
  los pacientes del seed, que no tienen correo real y cuyos avisos por correo fallan sin afectar a la demo.
- **Paso 12:** la orden se emite sobre la reserva del turno del médico nuevo, que es la que se atiende después. Es un paso
  del funcionario, pero lo cuenta Facundo, porque pasa en medio del día de la consulta.
- **Paso 13:** el botón «Emitir pase» aparece al terminar de registrar la consulta; también se puede emitir desde
  «Historial de atenciones».
