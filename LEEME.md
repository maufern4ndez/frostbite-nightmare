# Noche de Escarcha · Prototipo de terror — Fase 5: tienda del Game Pass

## Jumpscares (12 dic 2026)

Cuando te atrapa El Acechador, te ve El Musguero o pisas una trampa, una cara se te echa
encima a pantalla completa:
- **Sonido:** un grito con distorsión y un golpe grave.
- **Imagen:** tiembla y gira, se corta en franjas, se desdobla en rojo y azul y parpadea.
- **Pantalla:** destellos blancos y pantalla roja que late.
- **Final:** la imagen desaparece de golpe y tu vista vuelve roja, borrosa y temblando.

Solo lo ve el jugador al que le toca: en multijugador los demás no ven nada.

**Ya está puesto** en `NocheDeEscarcha_Pesadilla_fase5_optimizado.rbxlx`. Copia de antes:
`_backup_2026-12-12_antes_del_jumpscare/`.

| Dónde | Tipo | Nombre | Qué hace |
|---|---|---|---|
| ReplicatedStorage | ModuleScript | `Jumpscare` | Dibuja el susto y lo envía desde el servidor (nuevo) |
| ServerScriptService | Script | `JumpscareServer` | Crea el canal y gestiona las trampas (nuevo) |
| StarterPlayer > StarterPlayerScripts | LocalScript | `JumpscareClient` | Recibe los sustos, los precarga y añade la tecla J de prueba (nuevo) |
| ReplicatedStorage | ModuleScript | `GameConfig` | Nueva sección `GameConfig.Jumpscare` al final |
| StarterPlayerScripts | LocalScript | `CreatureClient` | La captura usa el susto nuevo |
| StarterPlayerScripts | LocalScript | `MusgueroClient` | Usa el susto nuevo y ya no está mudo |

Si quitas el módulo `Jumpscare` o pones `Enabled = false`, vuelven los sustos sencillos de antes.

### Poner tu imagen
1. Publica el juego (**File → Publish to Roblox**). Las imágenes solo se suben a juegos publicados.
2. **Window → Asset Manager → Import**, elige tu imagen (PNG o JPG). Roblox la revisa antes
   de aprobarla. Usa una imagen tuya o una que tengas permiso para usar.
3. En **Asset Manager → Images**, haz clic derecho en la imagen → **Copy ID to Clipboard**.
4. En `GameConfig`, pon `ImageId = "rbxassetid://EL_NUMERO",` (en la sección `Jumpscare`).
   Con eso, todos los sustos usan tu imagen, salvo el del Musguero, que sigue mostrando su
   modelo 3D. Si también quieres tu imagen en el del Musguero, borra su línea `ImageId = "",`.
- Si pegas el ID de un **Decal** en vez del de la imagen, se ve su miniatura, con menos
  calidad, y sale un aviso naranja en Output.
- Sin imagen, se ve la criatura en 3D o, si no hay criatura, una cara de reserva hecha con piezas.

### Ajustes (todos en `GameConfig.Jumpscare`)
- **Sonido:** `SoundId` (el grito), `Volume` (de 0 a 10), `SoundDuration` (los segundos que
  suena), `SoundStart` (para saltar el silencio del principio), `PlaybackSpeed` (el tono) y
  `SoundDistortion`.
- **Imagen:** `Duration` (los segundos que se ve), `Aftershock` (lo que dura el rojo después)
  e `ImageScaleType`: `"Crop"` llena la pantalla y `"Fit"` la muestra entera.
- **Efectos:** `ShakeIntensity`, `CameraShake`, `Glitch`, `RedScreen` y `Flashes`. Con
  `Flashes = false` no hay destellos ni parpadeos, lo mejor para jugadores sensibles a la luz.
- **Por susto:** en `Profiles` (`Acechador`, `Musguero`, `Trampa`), cada uno puede cambiar
  cualquier valor. En `Text`, `{criatura}` se cambia por el nombre de la criatura.
- Los gritos que vienen puestos son audios gratis de la Creator Store, elegidos porque
  cargan y suenan fuerte desde el principio. Escúchalos y cámbialos si quieres otros.

### Lanzar un susto
- **Trampa sin programar:**
  1. Crea una Part.
  2. Ponle `Transparency = 1`, `CanCollide` desactivado y `Anchored` activado.
  3. En **Properties → Tags**, añade la etiqueta `JumpscareTrigger`.
  4. Atributos opcionales: `Profile` (texto), `Text` (texto), `Once` (bool; por defecto solo
     salta una vez por jugador) y `Cooldown` (número).
  5. Para que salga en cada partida, la trampa tiene que ir dentro del mapa:
     - Saca el mapa como se explica en «Poner los fusibles donde tú quieras», más abajo.
     - Mete la Part dentro del mapa.
     - Devuelve el mapa a `ServerStorage > Maps`.

     Una trampa suelta en el Workspace del lobby también funciona.
- **Desde un Script:**
  `require(game.ReplicatedStorage.Jumpscare).Play(jugador, "Trampa", { Text = "NO MIRES" })`.
  `PlayAll("Trampa")` se lo lanza a todos.
- **Desde un LocalScript (solo en esa pantalla):**
  `require(game.ReplicatedStorage.Jumpscare).Play("Trampa")`.
- Un susto con más `Priority` corta al que se está viendo. Si llega uno igual o menor, no
  se repite ni se amontona.

### Probar
- **Solo:** pulsa Play y luego **J** (la tecla solo funciona en Studio).
- **Desde el servidor:** en la vista **Server**, escribe en la Command Bar
  `require(game.ReplicatedStorage.Jumpscare).PlayAll("Trampa")`.
- **Con 2 jugadores:** **Server & Clients**, 2 clientes. Cuando la criatura atrape a uno, o
  al tocar una trampa, el susto solo sale en la ventana de ese jugador.

## Repaso de optimización (9 dic 2026)

El juego funciona igual; son arreglos y optimizaciones internas (la persecución puede notarse algo más directa, ver abajo).

- **Ponerlo:** abre `NocheDeEscarcha_Pesadilla_fase5_optimizado.rbxlx` y guárdalo (parte de
  la copia de la fase 5). A mano: pega en tu place los siete scripts que cambian:
  `GameConfig`, `DarknessSetup`, `FlashlightServer`, `CreatureServer`, `MusgueroServer`,
  `FlashlightClient` y `CreatureClient`.
- `MusgueroServer.lua` ya está también como archivo suelto en `ServerScriptService/`.
- Copia de lo que había antes: carpeta `_backup_2026-12-09_antes_de_optimizar/`.
- Cambios: la compra del pase sube la batería al momento aunque el ID lleve comillas; un
  error suelto ya no apaga al Musguero para el resto del servidor; la criatura reutiliza
  sus parámetros de raycast y libera su camino al acabar; el HUD de la linterna y los
  efectos de la criatura hacen menos trabajo en cada frame.
- **Persecución más barata:** si la criatura te tiene a la vista, cerca (24 studs) y sin nada
  en medio, va recta hacia ti en vez de recalcular el camino cada 0,4 s. Si se atasca así,
  vuelve a calcular caminos. Para dejarlo como antes: `Creature.DirectChaseRange = 0,`.
- **Ajustes nuevos en `GameConfig.Darkness`** (por defecto todo se ve igual que antes):
  `PrioritizeLightingQuality = false,` y `LobbyLampShadows = false,` hacen el juego más
  fluido en móviles a cambio de peor luz.

## Fase 5 (lo nuevo)

- **Tienda en el lobby:** un mostrador con una pila verde a la derecha del punto de
  aparición (al aparecer, gira a la derecha). Mantén E en «Comprar» y sale la ventana de
  compra de Roblox. Al comprar sale «¡Gracias! Batería extendida activada» y el HUD dice
  LINTERNA+ con 135 s. El juego se sigue pudiendo completar gratis con las pilas del mapa.
- Scripts nuevos: `ShopServer` (Script) y `ShopClient` (LocalScript: suelta el ratón mientras
  compras y pone en el cartel el precio de cada jugador). Ningún otro script cambia.

**Ponerla:** abre `NocheDeEscarcha_Pesadilla_fase5.rbxlx` y guárdalo (parte de la copia de la
fase 4: si cambiaste tu place después, hazlo a mano). A mano: crea el **Script** `ShopServer`
en ServerScriptService y el **LocalScript** `ShopClient` en StarterPlayerScripts; guarda.

**Crear el Game Pass:**
1. Publica el juego (File > Publish to Roblox). Si ya lo publicaste, elige esa misma
   experiencia. Desde entonces ábrelo desde Roblox (inicio de Studio > tus experiencias), no
   desde el `.rbxlx`: el pase tiene que pertenecer a la misma experiencia.
2. En create.roblox.com > Creaciones, abre esa experiencia > Monetización > Pases >
   **Crear pase**: sube una imagen (máx. 512x512, .png o .jpg), escribe el nombre (por
   ejemplo «Batería extendida») y la descripción, elige cualquier categoría y pulsa
   **Crear pase**.
3. Abre el pase > Ventas: activa «Artículo en venta», pon el precio y pulsa
   **Guardar cambios**.
4. En Monetización > Pases, pasa el ratón por el pase, pulsa ⋯ y elige
   **Copiar ID de activo**.
5. Con el juego parado, abre GameConfig y, dentro de `GameConfig.GamePass`, cambia
   `ExtendedBatteryId = 0,` por `ExtendedBatteryId = 123456789,` (tu número, **sin
   comillas**, y deja la coma). Deja `StudioTestExtended = false,`. Guarda (Ctrl+S) y vuelve
   a publicar.

**Probar:**
- Al pulsar Play, el cartel debe decir «R$ <precio> · pulsa «Comprar»». Si dice «Ahora mismo
  no está a la venta», vuelve a Ventas y guarda. Si no sale ningún precio, revisa el ID.
- **Si el juego es de tu cuenta, Roblox te da tu propio pase:** al pulsar Play ya verás
  LINTERNA+ con 135 s y la tienda dirá «Ya tienes la batería extendida». Eso confirma que el
  ID funciona. La ventana de compra la ven los jugadores que no lo tienen (pruébalo con otra
  cuenta en el juego publicado).
- Sin pase todavía (ID 0): el cartel dice «Sin configurar». Con `StudioTestExtended = true`
  la tienda dice «Ya tienes la batería extendida» y la linterna tiene 135 s.
- Output avisa si falta ShopClient o si el ID lleva comillas.

---

# Fase 4: criatura y escondites

## Fase 4 (lo nuevo)

- **El Acechador** (nombre provisional) despierta 20 s después de empezar la partida y
  patrulla el edificio original. Con la linterna encendida te ve desde lejos (y al momento
  si le apuntas con ella); a oscuras, solo de cerca. Si te ve, te persigue un poco más
  rápido de lo que andas: rompe su línea de visión o escóndete.
- **Armarios de lamas** (cuatro, junto a las paredes del edificio original): mantén E para
  esconderte y otra vez para salir. Dentro no te detecta.
- **Efectos:** bordes oscuros y latido cuando está cerca, borde rojo si te persigue, y tu
  linterna parpadea si está muy cerca. Si te atrapa: susto y reapareces en el lobby.

**Ponerla:** abre `NocheDeEscarcha_Pesadilla_fase4.rbxlx` (parte de la copia de la fase 3)
y guárdalo. A mano (con la fase 3 ya puesta): pega el `GameConfig` nuevo y el `FuseServer`
nuevo (ahora no deja recoger fusibles desde dentro de un armario); crea el **Script**
`CreatureServer` en ServerScriptService y el **LocalScript** `CreatureClient` en
StarterPlayerScripts; guarda.

**Probar rápido:** con el juego parado, en `GameConfig.Creature` cambia `SpawnDelay = 20,`
por `SpawnDelay = 3,` (deja la coma). En tu mapa, el Acechador y los armarios están en el
edificio original, al otro lado de las tres alas.

**Si algo no va:** si a los 20 s no sale «Algo se ha despertado en el edificio...», mira
Output: CreatureServer tiene que ser un Script en ServerScriptService y GameConfig el de la
fase 4. Sin CreatureClient no hay efectos ni susto (CreatureServer lo avisa en Output).

**En tu mapa:** al destruir WallSouth queda su revestimiento de madera (un escalón de 2 studs
en la entrada al ala 1). La criatura lo cruza, pero puedes quitarlo en tu BuildPrototype.

---

# Fase 3: fusibles y salida

Cada archivo `.lua` de las carpetas se pega en el objeto del mismo nombre (sin `.lua`)
dentro del servicio de su carpeta en el Explorer de Roblox Studio.

## Qué hay hasta ahora

- **Fase 1:** primera persona, oscuridad, linterna con batería (90 s, 135 s con el Game
  Pass), pilas para recargar.
- **Fase 2:** lobby con 3 salas (de 1 a 4 jugadores), «Estoy listo», cada grupo juega en
  su propia copia del edificio, y escapar, caer o agotar el tiempo devuelve al lobby.
- **Fase 3:** la salida empieza **cerrada**. En cada partida aparecen 3 fusibles por el
  edificio; hay que llevarlos a la **caja de fusibles** que hay junto a la SALIDA. Al
  colocar el último, la puerta se abre y se puede escapar.

## Archivos

| Archivo | Tipo | Dónde | Último cambio |
|---|---|---|---|
| `ReplicatedStorage/GameConfig.lua` | ModuleScript | ReplicatedStorage | optimización |
| `ServerScriptService/DarknessSetup.lua` | Script | ServerScriptService | optimización |
| `ServerScriptService/FlashlightServer.lua` | Script | ServerScriptService | optimización |
| `ServerScriptService/MatchServer.lua` | Script | ServerScriptService | fase 2 |
| `ServerScriptService/FuseServer.lua` | Script | ServerScriptService | fase 4 |
| `ServerScriptService/CreatureServer.lua` | Script | ServerScriptService | optimización |
| `ServerScriptService/ShopServer.lua` | Script | ServerScriptService | fase 5 |
| `ServerScriptService/MusgueroServer.lua` | Script | ServerScriptService | optimización (antes solo en el place) |
| `ServerStorage/BuildPrototype.lua` | ModuleScript | ServerStorage | versión base (no la pegues) |
| `StarterPlayer/StarterPlayerScripts/FlashlightClient.lua` | LocalScript | StarterPlayerScripts | optimización |
| `StarterPlayer/StarterPlayerScripts/ObjectiveClient.lua` | LocalScript | StarterPlayerScripts | fase 3 |
| `StarterPlayer/StarterPlayerScripts/CreatureClient.lua` | LocalScript | StarterPlayerScripts | optimización |
| `StarterPlayer/StarterPlayerScripts/ShopClient.lua` | LocalScript | StarterPlayerScripts | fase 5 |
| `NocheDeEscarcha_Pesadilla_fase5_optimizado.rbxlx` | place | — | el más reciente |
| `NocheDeEscarcha_Pesadilla_fase2..5.rbxlx` | place | — | copias de cada fase |

`MusgueroClient` solo está dentro de los places.

Los places conservan tu BuildPrototype (las alas de invierno y el lobby decorado),
MusgueroServer y MusgueroClient.

> **No pegues `ServerStorage/BuildPrototype.lua` en tu place**: es la versión base, sin las
> alas de invierno ni los encuentros del Musguero.

## Cómo poner la fase 3

**A. Lo más fácil:** en Studio, File > Open from File > `NocheDeEscarcha_Pesadilla_fase3.rbxlx`,
y guárdalo con Ctrl+S. Ojo: parte de la copia de la fase 2. Si has cambiado tu place
después de la fase 2, usa B para no perder esos cambios.

**B. A mano en tu place:**
1. Abre GameConfig, Ctrl+A y pega el nuevo.
2. En ServerScriptService: + > **Script**, nómbralo `FuseServer`, borra lo que trae y pega
   `FuseServer.lua`.
3. En StarterPlayer > StarterPlayerScripts: + > **LocalScript**, nómbralo `ObjectiveClient`,
   borra lo que trae y pega `ObjectiveClient.lua`.
4. Guarda (Ctrl+S).

MatchServer, FlashlightServer, FlashlightClient, DarknessSetup, BuildPrototype y los
scripts del Musguero **no cambian**.

## Probar solo (Play o F5)

1. Entra en una sala y pulsa «Estoy listo».
2. Nada más aparecer verás arriba «Fusibles colocados 0/3 · busca más por el edificio».
   En tu mapa apareces al fondo de las alas de invierno: los fusibles están en el
   edificio original, al otro lado de las tres alas (y de sus Musgueros).
3. Los fusibles son cilindros ámbar con un brillo tenue. Mantén **E** para recogerlos.
4. La caja de fusibles es un armario metálico con tres pilotos rojos, junto a la puerta
   de SALIDA (sala este). Mantén **E** para colocar lo que lleves.
5. Con el tercero sale «¡La salida está abierta!», la puerta se vuelve verde y ya puedes
   escapar.

Si caes llevando fusibles, se quedan en el suelo donde caíste. Para verlo hacen falta 2
jugadores: si juegas solo, al caer se acaba la partida.

Para probar rápido, con el juego parado abre GameConfig y, dentro del bloque
`GameConfig.Fuses`, cambia `Required = 3,` por `Required = 1,` (no pongas 0). Vuelve a
ponerlo en 3 al acabar.

## Probar con 2 jugadores

1. En el menú desplegable de pruebas de Studio elige **Server & Clients**, pon **2** clientes
   y pulsa **Play** (F7). En la interfaz clásica: pestaña Test > Clients and Servers >
   Local Server, 2 Players > Start.
2. Se abren tres ventanas: el servidor, Player1 y Player2. La primera persona bloquea el
   ratón: para cambiar de ventana usa **Alt+Tab** (o Esc para soltar el ratón).
3. **Primero** mete a los dos en la zona de la misma sala (el letrero debe marcar `2/4`).
   **Después** pulsa «Estoy listo» en cada ventana.
4. Dentro, cuando uno recoge un fusible al otro le sale «X ha encontrado un fusible», y
   su objetivo cambia si ya no queda ninguno en el suelo. Podéis dividiros.
5. Si uno cae con fusibles, el otro recibe «X ha perdido un fusible» y puede ir a por él.
6. **End Session** cierra la prueba (en la interfaz clásica, **Cleanup**).

## Si algo no va

- **No sale arriba «Fusibles colocados 0/3» y la puerta no se abre nunca:** FuseServer no
  está funcionando. Tiene que ser un **Script** (no LocalScript) dentro de
  ServerScriptService. Mira la ventana Output (la del servidor si pruebas con 2 jugadores).
- **Los fusibles funcionan pero no se ve el objetivo:** falta ObjectiveClient (LocalScript en
  StarterPlayerScripts). FuseServer lo avisa en Output.
- Los avisos de montaje de MatchServer también salen en Output.

## Ajustes rápidos (GameConfig)

- `Fuses.Required` (3), `Fuses.MaxCarried` (3), `Fuses.HoldDuration` (0,5 s),
  `Fuses.MinSpawnDistance` (20), `Fuses.MinSeparation` (15).
- `Match.ExitOpenAtStart`: `true` para jugar sin fusibles, con la salida abierta.
- `Lobby.CountdownSeconds` (20), `Lobby.ReadyCountdownSeconds` (3), `Match.TimeLimitSeconds` (600).

## Poner los fusibles donde tú quieras (por ejemplo, en las alas)

Por defecto salen en 8 sitios del edificio original y la caja va junto a la salida. Para
elegir tú:
1. Con el juego parado, ejecuta en la Command Bar
   `require(game.ServerStorage.BuildPrototype:Clone())()` para tener el mapa en
   `ServerStorage > Maps > TestBuilding` (MatchServer ya no lo reconstruye si existe).
2. Arrástralo a Workspace para editarlo.
3. Dentro del mapa, crea una carpeta **FuseSpawns** con Parts apoyadas en el suelo: cada
   una es un sitio posible y el fusible se apoya en su cara de abajo. Para la caja, crea
   una Part **FuseBoxSpot**: la caja se apoya en su cara de abajo y mira hacia su cara
   Front. Al empezar la partida se vuelven invisibles.
4. Devuelve el mapa a `ServerStorage > Maps` y guarda.

## Montar todo desde cero (sin los places)

- ReplicatedStorage: `GameConfig` (ModuleScript).
- ServerScriptService: `DarknessSetup`, `FlashlightServer`, `MatchServer`, `FuseServer` (Scripts).
- ServerStorage: `BuildPrototype` (ModuleScript).
- StarterPlayer > StarterPlayerScripts: `FlashlightClient`, `ObjectiveClient` (LocalScripts).
- StarterPlayer > Properties: `CameraMode = LockFirstPerson`.
- Recomendado: Workspace > Properties > desmarca `StreamingEnabled`.
- MatchServer construye el lobby y el mapa al pulsar Play si faltan.

## Reglas para las siguientes fases

- Jugador: `InMatch` = vivo dentro de una partida; `MatchId` = su partida (0 = ninguna);
  `FusesCarried`; `Objective` (el texto que enseña ObjectiveClient).
- Mapa de cada partida (`Workspace > Matches > Match_<id>`): `MatchId`, `ExitOpen`,
  `State` (starting / running / ended), `StartedAt`, `EndsAt`, `FusesPlaced`, `FusesRequired`.
- Para matar a un jugador: `Humanoid.Health = 0` (MatchServer lo saca de la partida y
  FuseServer suelta sus fusibles).
- Todo lo que pertenezca a una partida va **dentro de su mapa**: se borra con él.

## Notas

- MusgueroClient usa `rbxasset://sounds/uuhhh.mp3`, que ya no viene con Roblox: el susto
  suena en silencio. Cambia ese `SoundId` por un audio de la Creator Store.
- Los sonidos de la linterna, las pilas y los fusibles son provisionales.
