# IA de la criatura (El Acechador) · 12 dic 2026

Solo cambia **un script**: `ServerScriptService/CreatureServer.lua`. Los demás siguen igual,
incluido el sistema de jumpscare (`CreatureClient`, `Jumpscare`, `JumpscareServer`,
`JumpscareClient`, `MusgueroClient`) y el `GameConfig`.

## Cómo ponerlo

1. En Studio, abre **ServerScriptService > CreatureServer**, pulsa Ctrl+A y pega
   el contenido de `ServerScriptService/CreatureServer.lua`. Guarda (Ctrl+S).
2. **No pegues el GameConfig entero**: la sesión del jumpscare le añadió su bloque
   `GameConfig.Jumpscare` y lo perderías. La IA funciona sin tocar el GameConfig.
3. Copia del script anterior: `_backup_2026-12-12_antes_de_IA/ServerScriptService/CreatureServer.lua`
   (para volver atrás, pégalo igual).

## Qué hace ahora

| Antes | Ahora |
|---|---|
| Te ve y te persigue al instante | **Sospecha** primero: se para, gira la cabeza hacia ti y viene a mirar. Si sigue viéndote, te **confirma** y grita (más rápido de cerca, con la linterna encendida o si te mueves). Si le apuntas con la linterna, te ve al momento, como antes |
| Solo te oye a 7 studs | A 7 studs te oye siempre. **Si andas, te oye a 18** (11 a través de paredes). **Si te quedas quieto, no te oye** |
| Ignora lo que pasa en el mapa | **Investiga ruidos**: encender o apagar la linterna, recoger pilas o fusibles, colocar fusibles, abrir o cerrar armarios y, al final, el estruendo de la salida al abrirse (se oye en todo el edificio) |
| Persigue en línea recta hacia donde te vio | **Anticipa**: si doblas una esquina, va adonde calcula que has ido. Si te oye correr, sabe por dónde vas. Arranca algo más lenta durante 1,2 s, para que tengas un instante para reaccionar |
| Al perderte, husmea al azar 8 s | **Te busca**: va adonde cree que huiste, **revisa los armarios cercanos** (se para delante y gruñe) y busca en círculos cada vez más amplios. A veces **finge irse y vuelve** en silencio |
| Armario = siempre a salvo | Si **te ve meterte** (te veía hace menos de 1 s), **te saca del armario**. Si antes rompes la línea de visión, estás a salvo, aunque puede pararse justo delante… |
| Patrulla al azar | **Director**: evita repetir zonas y prefiere donde vio a alguien. Si lleva 45 s sin encuentros, se acerca a vuestra zona y a veces se la oye gruñir a lo lejos. Tras atrapar a alguien o tras una persecución larga, **se aparta un rato** (un respiro) |
| Siempre igual | **Impredecible**: a veces acecha en silencio, con los ojos apagados y los pasos casi mudos; pausas y miradas al azar; ritmo de paseo irregular; no atina con la posición exacta de un ruido lejano |

**Multijugador:** cada criatura percibe solo a los jugadores de su partida, lanza como mucho
un rayo por jugador y decisión, y los ruidos se apuntan sin coste. Además, hay un
**presupuesto de caminos compartido por todo el servidor** (10 por segundo): con muchas
partidas a la vez no se dispara el gasto. Con varios jugadores no salta de uno a otro, salvo
que otro esté claramente más cerca. Si atrapa a uno, se aparta antes de ir a por el siguiente.

## Ajustes (opcional)

Para retocar la IA, añade **dentro** de `GameConfig.Creature = { ... }` (por ejemplo,
debajo de `DirectChaseRange = 24,`) un bloque así, solo con las claves que quieras cambiar:

```lua
	AI = {
		DetectTime = 0.6,          -- segundos viéndote de cerca hasta confirmarte (más = más permisiva)
		MoveHearRange = 18,        -- te oye andar desde aquí
		StalkChance = 0.5,         -- probabilidad de acechar en silencio, con los ojos apagados
		CatchHiddenIfSeen = true,  -- false = los armarios siempre te salvan
		SeenHideWindow = 1,        -- «te ha visto entrar» si te vio hace menos de esto
		DoubleBackChance = 0.35,   -- probabilidad de fingir que se va y volver
		CalmTime = 45,             -- segundos sin encuentros hasta que se acerca
		RetreatTime = 10,          -- segundos que se aparta tras atrapar a alguien
		PathBudgetPerSecond = 10,  -- caminos por segundo en todo el servidor
	},
```

Todas las claves y sus valores por defecto están en `AI_DEFAULTS`, al principio de
CreatureServer. Un valor del tipo equivocado (por ejemplo, con comillas) se ignora.
`GameConfig.Creature.GrowlSoundId = "rbxassetid://…"` (opcional) cambia el gruñido; si no
lo pones, usa el grito ralentizado.

Para hacer ruido desde otro script (servidor):
`game.ServerStorage.CreatureNoise:Fire(posición, radio)`.

## Probar en Studio

Con el juego parado, pon `SpawnDelay = 3,` en `GameConfig.Creature` (déjalo luego en 20).
Play, entra en una sala, «Estoy listo», y ve al edificio original.

1. **Sospecha:** a oscuras, ponte a unos 14 studs delante de ella. Debe pararse, girarse
   hacia ti y acercarse antes de gritar. Si te alejas rápido, no llega a confirmarte.
2. **Linterna:** apúntale a la cara: grita al momento.
3. **Oído:** detrás de una pared, anda cerca: viene a mirar. Quieto, pasa de largo
   (salvo a menos de 7 studs).
4. **Ruido:** enciende y apaga la linterna a unos 10 studs, fuera de su vista: viene.
5. **Persecución:** que te vea, dobla una esquina y sigue corriendo: debe tomar la
   misma dirección, no quedarse en la esquina.
6. **Búsqueda:** rompe la línea de visión, espera un segundo y métete en un armario
   cercano. Debe llegar, pararse delante (el latido se dispara), gruñir e irse.
7. **Visto entrar:** métete en un armario mientras te mira: debe abrirlo y atraparte
   (susto del sistema de jumpscare y vuelta al lobby).
8. **2 jugadores** (Server & Clients, 2): después de atrapar a uno, se aparta un rato
   y sigue con el otro. En Output no debe salir ningún `[CreatureServer]` en rojo.

Si algo falla, Output (ventana del servidor) muestra `[CreatureServer] …` con la línea.
