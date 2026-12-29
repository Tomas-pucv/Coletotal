# Pruebas en teléfono de la 0.4.5

Lo que las pruebas automáticas no pueden comprobar. **Ninguna de las causas por
las que se caen los conductores se ha reproducido todavía en un teléfono**: la
sección 1 es la que decide si quedaron resueltas.

**Qué hace falta**

- Un teléfono de chofer (A) y otro de pasajero (B) mirando el mapa, de
  preferencia afuera o junto a una ventana.
- Ojalá dos teléfonos de chofer: uno con Android 12 o anterior y otro reciente.
  Mejor aún si uno es de un conductor al que se le haya caído el turno.
- Si A ya tiene ColeTotal instalada y Android rechaza el APK, es porque está
  firmado con otra llave: hay que desinstalar la anterior primero.

## 1. Que el turno no se caiga

En A, iniciar un turno y aceptar los permisos. En B, el colectivo tiene que
seguir moviéndose, o volver solo, después de cada paso.

| # | En el teléfono A | Qué tiene que pasar | ¿Bien? |
|---|---|---|---|
| 1.1 | Iniciar el turno | Aparece la notificación «ColeTotal: en servicio» | |
| 1.2 | Botón o gesto **Atrás** en la pantalla del turno | La app se esconde y el turno sigue | |
| 1.3 | **Deslizar la app fuera de recientes** y esperar 1 minuto | La notificación sigue y B lo ve moverse | |
| 1.4 | Volver a abrir la app tras 1.3 | Sigue «En servicio» y el mapa se dibuja entero (calles y líneas) | |
| 1.5 | Iniciar un turno y **bloquear el teléfono de inmediato**; desbloquear al minuto y abrir la app | La notificación está puesta | |
| 1.6 | Bloquear la pantalla **20 minutos** | B lo ve moverse todo el rato | |
| 1.7 | Usar Waze o Google Maps 10 minutos | Igual | |
| 1.8 | Apagar el GPS 1 minuto y encenderlo | Avisa que no hay GPS y se recupera solo | |
| 1.9 | Modo avión 2 minutos y quitarlo | Avisa «Sin conexión» y se recupera solo | |
| 1.10 | Pasar de wifi a datos móviles y esperar 3 minutos | B no lo ve atenuado («sin señal») | |
| 1.11 | Ajustes → Aplicaciones → ColeTotal → **Forzar detención**; abrir la app | Dice «Tu turno se cortó a las HH:MM» y ofrece continuar | |
| 1.12 | Terminar el turno | Se va la notificación y B deja de verlo | |

**1.3 y 1.4 son las más importantes.** Si falla alguna, anotar marca, modelo,
versión de Android y hora: con la hora se encuentra el turno en Firestore, en
`garitas/{garitaId}/auditoria_turnos`. Un turno interrumpido trae ahí el motivo que
informa Android (`salida`, desde Android 11) y los datos del teléfono
(`telefono`).

## 2. Cada cuánto se envía la posición

- Con el auto andando, B debería ver un movimiento por segundo; detenido, una
  actualización cada 5 segundos.
- Al terminar, comparar `posicionesEnviadas` con `duracionSegundos` en
  `auditoria_turnos`.
- Anotar la batería al empezar y después de una hora: enviar cada segundo gasta
  más que cada 3.

## 3. Mapa del pasajero

- Sin elegir una línea: un icono por línea, ninguna dibujada, y todos los
  colectivos en servicio, también los lejanos.
- Al tocar un icono: sólo esa línea, con flechas que muestren hacia dónde va, y
  sólo sus colectivos.
- «Ver todas las líneas»: donde comparten calle van una al lado de la otra.
- Al girar el mapa con dos dedos, los autos giran con él.
- Repetir en claro, oscuro y satelital. Con todas las líneas, fijarse si el mapa
  va lento en un teléfono modesto.

## 4. Pantalla del chofer

- El recorrido se lee de un vistazo con el teléfono en el soporte, y «Cambiar»
  se acierta sin mirar mucho.
- Los colegas se ven con su recorrido y su patente.
- En la vista 3D, los autos de los colegas quedan alineados con su calle, también
  al doblar: el que va adelante se ve de espaldas y el que viene, de frente.

## 5. Contraseñas

Con cuentas de prueba, **fuera de turno**.

- Registrar un chofer nuevo con correo, código y patente.
- «¿Olvidaste tu contraseña?»: llega el correo (revisar el no deseado) y la
  contraseña nueva sirve.
- Con una cuenta antigua, sólo con patente: entra igual que siempre. Después,
  «Agrega tu correo»: tras abrir el enlace se entra con el correo y ya no con la
  patente.
