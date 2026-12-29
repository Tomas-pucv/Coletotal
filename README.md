# ColeTotal 🚖

Aplicación móvil para la gestión de líneas y flotas de **taxis colectivos** en
la Región de Valparaíso, con foco inicial en Transportes Serrano (Quilpué).

El pasajero ve dónde vienen los colectivos y qué línea le conviene tomar; el
conductor transmite su posición durante su turno; el administrador de garita
dibuja las líneas y supervisa la flota en vivo.

Los colectivos **no tienen paraderos fijos**: paran donde se les hace la seña,
a lo largo de todo su recorrido. La app trabaja con ese modelo operativo: cada
línea es un trazado continuo de ida y otro de vuelta, y al pasajero se le indica
en qué punto exacto de la línea subirse (punto de seña) y dónde bajarse.

Proyecto de título — Escuela de Ingeniería Informática, Pontificia Universidad
Católica de Valparaíso.

---

## Perfiles de usuario

La app tiene tres perfiles, y el menú lateral muestra en todo momento cuál está
activo y qué permite hacer.

| Perfil | Cómo se entra | Para qué sirve |
|---|---|---|
| **Invitado** | Sin registro | Consultar el mapa y las líneas, buscar cómo llegar y ver los colectivos en circulación |
| **Colectivero** | Correo + contraseña (o patente, en las cuentas anteriores a la 0.4.5) | Transmitir su posición a los pasajeros y a la garita durante el turno |
| **Administrador de garita** | Correo + contraseña | Dibujar las líneas, gestionar choferes y monitorear la flota |

Los dos perfiles con cuenta se registran con un **código de garita** que entrega
el administrador. El código determina el rol: no se elige en el formulario, y
las reglas de Firestore lo verifican en el servidor al crear la cuenta.

**Contraseña olvidada:** «¿Olvidaste tu contraseña?» manda un enlace al correo.
Las cuentas que sólo tienen patente no reciben correo: su chofer puede agregar
uno desde el menú, fuera de turno, y desde que lo confirma entra con él. Si ya
perdió la contraseña, el administrador deshabilita la cuenta y le entrega un
código nuevo.

## Funcionalidades

### Pasajero (no requiere cuenta)

- Mapa interactivo con seguimiento de la ubicación, recentrado, zoom y rotación.
- **Colectivos en vivo** sobre el mapa, identificados con el color y la etiqueta
  de su línea/variante (p. ej. `"10 T"`). Una unidad que lleva más de 45 s sin
  señal se dibuja atenuada, y a los 3 min desaparece.
- **Sin límite de distancia**: se ven todos los colectivos en servicio y un
  ícono por línea, sin trazar los recorridos. Al tocar un ícono o un colectivo,
  o al elegir una línea en la pestaña **Líneas**, se dibuja sólo esa línea con
  sus colectivos. El botón **Ver todas las líneas** las traza todas; donde
  comparten calle, cada una va por su carril.
- Al tocar un colectivo: su patente, su línea y variante, hacia qué terminal se
  dirige, hace cuánto se lo vio y su trazado dibujado sobre el mapa.
- **Buscador de direcciones y optimizador híbrido en cascada (2 niveles)**: se
  escribe a dónde se quiere ir y la app propone qué línea tomar y en qué
  sentido, utilizando un modelo subrogado de optimización espaciotemporal
  (`HybridRouteOptimizer`) en dos niveles:
  - **Nivel 1 (Subrogado en memoria con tablas acumuladas $O(1)$)**: filtra y
    evalúa en microsegundos los pares de subida y bajada sobre cada polilínea,
    ponderando los tramos peatonales ($\alpha = \gamma = 2$, $\beta = 1$) con
    factor de tortuosidad $\tau = 1,25$.
  - **Nivel 2 (Ruta exacta con Valhalla)**: al seleccionar una sugerencia, el
    candidato elegido se verifica contra el grafo peatonal de Valhalla en el
    teléfono para trazar la ruta a pie exacta hasta el punto de seña con su
    distancia y tiempo reales.
  Incluye un catálogo local de 26 lugares de Quilpué y normalización insensible
  a tildes.
- **Puntos de seña** en vez de paraderos. Al seleccionar una línea se dibujan
  sus dos sentidos lado a lado, el que se elige a todo color y con flechas de
  sentido de marcha y el otro más claro, un punto de seña por sentido ("Hacia Alto el Yugo", "Hacia el
  centro"), la ruta a pie hasta el punto de subida y los terminales marcados
  con el nombre oficial de la cartola. En un viaje armado se resalta sólo el
  tramo que se recorre arriba del colectivo.
- Cada colectivo en el mapa es un auto negro con su letrero amarillo que gira
  hacia donde va, se desliza suavemente de una posición a la siguiente y lleva
  debajo una etiqueta con su línea y su color.
- Pestaña **Líneas**: las líneas activas de la garita ordenadas de la más
  cercana a la más lejana, con cuántos colectivos circulan en cada una.
- **Ruta a pie** hasta el punto donde hacerle la seña al colectivo, con
  distancia y tiempo caminando, y marcas de dónde subirse y bajarse.

### Colectivero

- Su pestaña **Turno** es un mapa de navegación: el chofer es una flecha y
  abajo está el botón de **Iniciar turno**. En turno, la cámara se inclina,
  gira con el sentido de marcha y deja la flecha en la parte inferior; se aleja
  dinámicamente a mayor velocidad. Al mover el mapa deja de seguirlo y aparece
  **Volver a centrar**; el botón **2D/3D** alterna entre la vista plana con el
  norte arriba y la de navegación. La pantalla permanece encendida durante el
  turno. La app solicita permiso de notificaciones y exclusión de ahorro de
  batería, y explica los ajustes propios de cada marca de teléfono que pueden
  cortar la transmisión.
- En el mapa se destaca su línea con las flechas de su sentido, las demás
  líneas atenuadas y los demás colectivos en servicio, con su línea y patente
  (p. ej. `"10 T · BBCC·12"`).
- Las pestañas del chofer son Turno, Líneas y Preferencias.
- Elección del **recorrido** que se está cubriendo, con un botón a todo el
  ancho (se recuerda entre turnos y se puede cambiar en pleno turno).
- Transmisión GPS en segundo plano mientras el turno está activo, con
  servicio en primer plano y notificación persistente: cada 1 s en movimiento y
  cada 5 s detenido. El turno sigue aunque se cierre la pantalla de la app.
- Confirmación en vivo de la última posición enviada y aviso cuando no hay GPS
  o conexión; ambos se reintentan solos.
- Si el teléfono cierra la app a mitad del turno, al volver a abrirla pregunta
  si continuarlo o terminarlo. Nunca vuelve a transmitir sin preguntar.
- Auditoría del turno (pérdidas de GPS y de señal, cambios de recorrido, motivo
  por el que Android cerró la app, y marca, modelo y versión del teléfono) que
  se sube a Firestore al terminar.
- Aviso de consentimiento de geolocalización (Ley 19.628).

### Administrador de garita

- Portada con métricas: unidades en servicio, líneas activas y choferes.
- **Recorridos y Cartola Oficial MTT (D.S. 212)**: cada línea cuenta con su
  nombre, metadatos de cartola (`linea`, `codigoVariante`, `nombreVariante`,
  `callesIda`, `callesVuelta`), color y su recorrido de **ida** y de **vuelta**.
  Se pueden dibujar sobre el mapa punto por punto o importar directamente
  pegando la secuencia de calles de la Cartola MTT (`CartolaResolver`), que
  cruza las intersecciones contra el grafo vial local
  (`intersecciones_valparaiso.json`) y ajusta el trazado con Valhalla sin giros
  en U (`break_through`). Encender o apagar una línea es un interruptor en la
  lista.
- **Choferes**: padrón de la garita con indicador de quién está en servicio e
  interruptor para habilitar o deshabilitar el acceso. Deshabilitar a un
  chofer cierra su sesión (y su turno) en segundos.
- **Flota**: mapa y lista en vivo de las unidades, con su estado, hace cuánto
  se las vio y, al tocar una, su recorrido. Se puede filtrar por garita.
- Sin señal, los cambios se guardan igual y se sincronizan al volver la red.

### Transversal

- Interfaz en español, adaptable a teléfono y tablet (barra inferior o rail
  lateral según el ancho).
- Tema claro / oscuro / automático, ajuste de tamaño de fuente y modo compacto.
- Las líneas se muestran sin conexión gracias a la caché offline de
  Firestore: su trazado viene calculado, no se pide a ningún servidor.
- El mapa viene dentro del APK: Chile entero en vista general y la Región de
  Valparaíso con todas sus calles, más un índice de sus calles para el
  buscador. Funcionan sin señal y sin claves de API; sólo la vista satelital
  necesita conexión (ver [Mapa base offline](#mapa-base-offline)).
- Ninguna acción espera indefinidamente al servidor: sin señal, terminar el
  turno, cerrar sesión o guardar un cambio terminan en segundos y lo
  pendiente se sincroniza después.

## Stack tecnológico

| Herramienta | Rol |
|---|---|
| Flutter / Dart | Desarrollo multiplataforma |
| `maplibre_gl` (MapLibre Native) | Mapa interactivo dibujado con la GPU; lee el mapa base offline (PMTiles de OpenStreetMap vía Protomaps) dentro del APK |
| Photon (OpenStreetMap) | Direcciones con numeración, cuando hay conexión |
| Esri World Imagery | Vista satelital (requiere conexión) |
| `geolocator` | GPS del dispositivo y seguimiento en segundo plano |
| Firebase Authentication | Sesiones de choferes y administradores |
| Cloud Firestore | Usuarios, garitas y líneas (recorridos) |
| Firebase Realtime Database | Telemetría GPS de alta frecuencia |
| Valhalla (dentro del teléfono), con OSRM de respaldo / OpenRouteService | Rutas a pie y trazado de los recorridos, también sin conexión |
| `shared_preferences` | Preferencias e historial local |

**Requisitos:** Flutter ≥ 3.47, Dart ≥ 3.13 y JDK 21. Probado en Android; iOS necesita
además `ios/Runner/GoogleService-Info.plist`, que no está en el repositorio.

## Puesta en marcha desde cualquier PC (Guía rápida de evaluación)

El repositorio incluye dentro de `assets/map/` el mapa base offline (`.pmtiles`),
el índice de 24.785 calles de la región, el índice de 6.019 cruces de Quilpué y
el grafo de ruteo de Valhalla, además de la configuración de cliente de Firebase
(`lib/firebase_options.dart` y `android/app/google-services.json`). Por ello,
**no se requiere configurar claves de API ni levantar servidores locales** para
compilar y ejecutar la aplicación desde cualquier computador.

### 1. Requisitos previos en el PC

1. **Flutter SDK** (≥ 3.47, incluye Dart ≥ 3.13) y **Git** en el `PATH`.
   Probado con Flutter 3.50.4.
2. **Android Studio** (o Android SDK + Command-line Tools) con un **dispositivo
   Android físico** conectado por USB (con *Depuración por USB* activa, Android
   7.0 / API 24 o superior) o un **Emulador Android (`arm64-v8a` o `x86_64`)**.
   La compilación necesita **JDK 21**, que exige `maplibre_gl`; las versiones
   recientes de Android Studio lo incluyen. Con otro JDK instalado:
   `flutter config --jdk-dir <ruta>`.
   > **Nota:** MapLibre Native y el motor nativo de Valhalla corren sobre
   > **Android**. No se debe elegir Windows Desktop como destino de ejecución,
   > ya que `maplibre_gl` no tiene implementación nativa para escritorio.

### 2. Comandos para verificar y lanzar la aplicación

Abrir una terminal en la raíz del proyecto y ejecutar:

```bash
# 1. Descargar dependencias y generar archivos de localización
flutter pub get
flutter gen-l10n

# 2. (Opcional) Verificar análisis estático y batería de pruebas automatizadas (sin red)
flutter analyze
flutter test

# 3. Ver dispositivos Android conectados / emuladores activos
flutter devices

# 4. Lanzar la aplicación (usa el GPS real del dispositivo)
flutter run
```

También es posible generar el APK instalable directamente con:

```bash
flutter build apk --release --split-per-abi
```
El archivo resultante queda en `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.

---

## Configuración de un proyecto Firebase propio (opcional)

La aplicación ya viene conectada al proyecto Firebase del caso de estudio y
arranca como **Invitado** mostrando el mapa y los recorridos sin configuración
adicional. Si se desea desplegar un entorno Firebase propio desde cero:

1. **Authentication → Sign-in method**: habilitar *Correo electrónico/contraseña*.
   En **Templates** se puede revisar el texto en español de los correos de
   recuperación y de cambio de correo.
2. **Firestore Database**: crearla en modo producción (la región es permanente).
3. **Desplegar las reglas**, que están versionadas en el repositorio:
   ```bash
   firebase deploy --only firestore:rules,database
   ```
4. **Sembrar los datos mínimos** desde la consola o con `scripts/gestionar_garitas_y_codigos.js`:
   - `garitas/{id}` → `{ nombre, comuna }`
   - `codigos_acceso/{CÓDIGO}` → `{ garitaId, rol: "colectivero", activo: true }`
   - otro `codigos_acceso` con `rol: "administrador"`

   El id del documento **es** el código que se entrega a la persona, así que
   conviene que sea largo, no adivinable y en mayúsculas (p. ej.
   `SERRANO-CHO-7K4M9`). Los códigos **no** se guardan en el repositorio: el
   script de datos de prueba los recibe por variables de entorno
   (`CHOFER_CODE`, `ADMIN_CODE`, `TEST_DRIVER_PASSWORD`).
5. Entrar como administrador y cargar las variantes de la línea (menú → Recorridos).

### Claves de API

El mapa, el buscador y la vista satelital no usan claves. La única opcional es
la de OpenRouteService, que mejora el ruteo:

```bash
flutter run --dart-define=ORS_API_KEY=tu_clave
```

Sin `ORS_API_KEY` la ruta a pie la calcula Valhalla, igual que el trazado de
las líneas. En Android corre **dentro del teléfono**, sin conexión, con el
grafo de calles de la región que viene en el APK. Fuera de la región, en iOS y
en la web se le pregunta a OSRM (servidores públicos de FOSSGIS a pie y de
demostración en auto). Ninguno pide clave.

OSRM es sólo el respaldo: en auto pasa por huellas y caminos de servicio
(estacionamientos, accesos privados). Valhalla se limita a calles públicas. La
ruta a pie, en cambio, va a propósito por pasajes y escaleras.

El trazado de cada sentido de una línea es la ruta en auto que pasa por los
puntos que marcó la garita, en orden. Si un tramo sale por otra calle, se
agrega un punto sobre la calle correcta y el trazado se rehace solo.

## Mapa base offline

Los mapas no descargan teselas: las traen en `assets/map/`, generadas a partir
de OpenStreetMap con `scripts/mapa_base/build.js`.

| Archivo | Contenido | Peso |
|---|---|---|
| `chile.pmtiles` | Chile continental y el mar al oeste, zoom 0–10 (rutas, calles principales, ciudades) | 24 MB |
| `valparaiso.pmtiles` | Región de Valparaíso, zoom 11–15 (todas las calles, edificios, lugares) | 35 MB |
| `style_*.json`, `sprites/`, `fonts/` | Estilos de MapLibre (claro, oscuro y satelital), con sus íconos y las tipografías de los nombres. Sin comercios ni numeración de casas: tapaban los nombres de las calles | 1,5 MB |
| `preview_*.png` | Miniaturas del selector de estilo | 80 KB |
| `calles_valparaiso.json` | Índice de unas 25 mil calles de la región, para buscar sin señal | 1,2 MB |
| `intersecciones_valparaiso.json` | Grafo de intersecciones viales de la región para resolver cartolas MTT (`CartolaResolver`) sin red | 2,8 MB |
| `ruteo_valparaiso.tar` | Grafo de calles de Valhalla de la región, para calcular rutas sin señal (del extracto de Chile de Geofabrik) | 65 MB |
| `basemap.json` | Build de origen, tamaño de cada archivo y lista de íconos y tipografías | — |

MapLibre dibuja el mapa con la GPU del teléfono. Cada estilo usa las dos
fuentes: la de Chile abajo y la de la región encima, que la tapa donde tiene
datos; dentro de la región, desde el zoom 11, las etiquetas las pone sólo la
de detalle. En el primer arranque tras instalar, la app copia los `.pmtiles`,
los íconos, las tipografías y, ya con el mapa a la vista, los datos de ruteo a
su carpeta de datos (MapLibre y Valhalla los leen de
archivos); en los siguientes los reutiliza mientras no cambie el mapa.

Para actualizar el mapa (con una vez por semestre basta; cada actualización
suma unos 125 MB a la historia de git):

1. Instalar el CLI `pmtiles` desde
   [go-pmtiles/releases](https://github.com/protomaps/go-pmtiles/releases) y
   dejarlo en el PATH (o su ruta en la variable `PMTILES_BIN`). Para los datos
   de ruteo, además, Python con pyvalhalla (la misma versión de Valhalla que
   trae la app):
   ```bash
   python -m venv scripts/mapa_base/.venv
   scripts/mapa_base/.venv/Scripts/pip install pyvalhalla==3.9.1 shapely   # en Linux/macOS: .venv/bin/pip
   ```
2. Generar:
   ```bash
   npm ci --prefix scripts/mapa_base
   node scripts/mapa_base/build.js
   ```
   Toma el build diario más reciente de Protomaps (o uno fijo con
   `--build=AAAAMMDD`; se guardan sólo los de la última semana). Con
   `--solo=estilos` (o `teselas`, `iconos`, `fuentes`, `calles`, `regiones`,
   `miniaturas`, `ruteo`) rehace sólo una parte. El ruteo baja el extracto de
   Chile de Geofabrik (unos 350 MB, queda en `scripts/mapa_base/.cache`) y
   arma el grafo en unos minutos; conviene regenerarlo junto con las teselas,
   para que el mapa y las rutas muestren las mismas calles. Los estilos se validan contra la
   especificación de MapLibre, y las miniaturas se dibujan con MapLibre
   Native, el mismo motor de la app. Si npm tiene `ignore-scripts` activo, el
   motor queda sin su binario; se baja así:
   ```bash
   cd scripts/mapa_base/node_modules/@maplibre/maplibre-gl-native
   npx node-pre-gyp install --fallback-to-build=false
   ```
3. `flutter test`: `test/basemap_test.dart` comprueba que los estilos apunten
   a archivos que existen y que los límites de `lib/config/map_config.dart`
   sigan coincidiendo con los archivos. Cada archivo tiene que quedar bajo los
   100 MB que acepta GitHub.

**Créditos y licencias.** Datos del mapa © colaboradores de OpenStreetMap
(ODbL), en teselas y estilos de [Protomaps](https://protomaps.com) (BSD/ODbL);
la app lo indica en una esquina de cada mapa. Tipografías Noto Sans (OFL).
Motor del mapa: [MapLibre](https://maplibre.org) (BSD). Límites para recortar:
[geoBoundaries](https://www.geoboundaries.org) (Chile: Natural Earth, dominio
público; regiones y comunas: Biblioteca del Congreso Nacional, CC BY 3.0 IGO).
Vista satelital: Esri World Imagery.

El colectivo del mapa (`assets/map/colectivo.png`, 24 direcciones) es un dibujo
propio, sin imágenes de terceros. Para cambiarlo se edita su modelo y se vuelve a
generar: `dart run scripts/sprite_colectivo/generar.dart`.

## Estructura del proyecto

```
lib/
├── config/       Centro, límites y zoom del mapa; versión instalada
├── l10n/         Textos en español (ARB + generados)
├── models/       AppUser, Recorrido (ida y vuelta), ColectivoActivo, Garita
├── navigation/   Destinos y qué ve cada rol
├── screens/      admin/ · auth/ · driver/ · mapa, líneas, preferencias
├── services/     Estado de la app en singletons ChangeNotifier (sesión,
│                 líneas, telemetría, turno) más utilidades sin estado
│                 (geocodificación, planificador de viajes, ruteo)
├── theme/        Tema Material 3, colores semánticos, espaciado
├── utils/        Formato de distancias, patentes, errores
└── widgets/      Menú lateral, sugerencias de viaje, buscador, mapa
```

Verificación: `flutter analyze` y `flutter test` (375 pruebas, sin red ni
Firebase). Entre ellas hay pruebas de contrato que leen `firestore.rules` y
`database.rules.json` y fallan si el cliente escribe un campo que las reglas
rechazarían, pruebas de accesibilidad de las pantallas principales (letra al
doble, tamaño de los botones, contraste), y pruebas de estrés para el resolvedor
de cartolas MTT y el optimizador híbrido de rutas.

## Publicar una versión

1. Subir `version:` en `pubspec.yaml` (p. ej. `0.4.5+6`). Es la única fuente:
   la app la lee del propio APK para mostrarla en Preferencias y registrarla en
   la auditoría de turnos.
2. Firmar siempre con la **misma** llave, o Android rechaza el APK nuevo
   encima del instalado. La llave se crea una sola vez y se guarda fuera del
   repositorio, con una copia en otro lugar. La de la 0.4.5 es nueva: quien
   tenga la 0.4.4 debe desinstalarla antes. Para crearla:
   ```bash
   keytool -genkey -v -keystore coletotal-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias coletotal
   ```
   y `android/key.properties` (ignorado por git):
   ```properties
   storePassword=...
   keyPassword=...
   keyAlias=coletotal
   storeFile=C:/ruta/a/coletotal-release.jks
   ```
   Sin ese archivo el APK se firma con la llave de debug del computador.
3. Compilar un APK por arquitectura y subirlos a GitHub Releases:
   ```bash
   flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
   ```
   El de `arm64-v8a` (casi todos los teléfonos actuales) pesa 131 MB: 60 son el
   mapa base, 27 los datos de ruteo y el resto, sobre todo, los motores de
   MapLibre y Valhalla. Siempre con `--split-per-abi`: le suma 2000 al número
   interno de versión (1000 en el de 32 bits), y Android no instala encima un
   APK con un número más bajo.

## Limitaciones conocidas

- **Las cuentas de chofer creadas en la 0.4.5 no entran en la 0.4.4**, que sólo
  acepta la patente.
- **Las líneas que pasan dos veces por el mismo lugar** (un circuito que vuelve
  por la misma calle en el mismo sentido) se recomiendan por su primera pasada:
  el punto más cercano de un trayecto es el primero que encuentra.
- **El cálculo de ETA todavía no está implementado.**
- Las reglas de Realtime Database no pueden consultar Firestore: no saben si un
  chofer está deshabilitado, y el `garitaId` de la telemetría se filtra del
  lado del cliente. Tampoco saben el rol, así que cualquier cuenta registrada
  podría publicar una posición. La app cierra la sesión de un chofer deshabilitado en
  cuanto la garita lo marca, pero las reglas por sí solas no lo impedirían.
- La notificación del turno necesita, en Android 13 o superior, el permiso de
  notificaciones; sin él el servicio sigue transmitiendo, pero la
  notificación no se ve.
- **La vista satelital necesita conexión.** Ningún proveedor gratuito permite
  llevar fotos aéreas dentro de una app; sin señal se ven sólo las etiquetas.
- **El mapa base es una foto de OpenStreetMap a la fecha de su build** (ver
  `assets/map/basemap.json`): una calle nueva aparece recién al regenerarlo y
  publicar otro APK. Fuera de la Región de Valparaíso el detalle es menor.
- El buscador offline encuentra calles, no numeraciones; "Freire 1234" sigue
  necesitando conexión (Photon).
- **Las rutas sin conexión son sólo de Android y de la región.** iOS (sin
  puente a Valhalla todavía) y los puntos fuera de la Región de Valparaíso
  usan OSRM, que necesita red.
- **El mapa no funciona en el escritorio.** MapLibre para Flutter sólo existe
  para Android, iOS y la web; en Windows la app muestra el fondo del mapa sin
  calles. Los marcadores son imágenes dentro del mapa nativo: con TalkBack
  activo, la app pone encima de cada uno un botón invisible con su
  descripción, que se reubica cada vez que el mapa se detiene.

## Descargas

Obtener la última versión del APK en la sección
[releases](https://github.com/Tomas-pucv/Coletotal/releases).
