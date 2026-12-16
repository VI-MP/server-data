# voice

[English](#english) · [Español](#español) · [Português](#português) · [Français](#français) · [Deutsch](#deutsch)

## English

Voice chat for every player: push to talk, heard by the players nearby, with a HUD bottom right. VI:MP only carries voice (microphone, the server's relay, FiveM's Mumble natives); **this resource is the voice chat**: without it, or another voice resource such as pma-voice, no player's microphone opens.

- Each player picks the microphone, speakers, volume and push-to-talk key in the launcher's Settings or the F2 menu (N by default).
- `setr voice_range 15`: metres you are heard at. `setr voice_hud off`: no HUD (draw your own with `GetVimpVoiceState()`).
- The HUD uses VI:MP's resource drawing, which each player turns on with `resource_drawing=1` while it is experimental.
- pma-voice can take its place: ensure that instead.

```
ensure voice
```

## Español

Chat de voz para cada jugador: pulsar para hablar, lo oyen los jugadores cercanos, con un HUD abajo a la derecha. VI:MP solo transporta la voz (micrófono, el reenvío del servidor, los natives Mumble de FiveM); **este recurso es el chat de voz**: sin él, u otro recurso de voz como pma-voice, no se abre el micrófono de ningún jugador.

- Cada jugador elige micrófono, parlantes, volumen y tecla para hablar en los Ajustes del launcher o en el menú F2 (N por defecto).
- `setr voice_range 15`: metros a los que te oyen. `setr voice_hud off`: sin HUD (dibuja el tuyo con `GetVimpVoiceState()`).
- El HUD usa el dibujo de recursos de VI:MP, que cada jugador activa con `resource_drawing=1` mientras sea experimental.
- pma-voice puede reemplazarlo: haz `ensure` de ese en su lugar.

```
ensure voice
```

## Português

Chat de voz para cada jogador: aperte para falar, ouvido pelos jogadores próximos, com um HUD no canto inferior direito. O VI:MP só transporta a voz (microfone, o repasse do servidor, os natives Mumble do FiveM); **este recurso é o chat de voz**: sem ele, ou outro recurso de voz como o pma-voice, o microfone de nenhum jogador é aberto.

- Cada jogador escolhe microfone, alto-falantes, volume e tecla para falar nas Configurações do launcher ou no menu F2 (N por padrão).
- `setr voice_range 15`: metros em que você é ouvido. `setr voice_hud off`: sem HUD (desenhe o seu com `GetVimpVoiceState()`).
- O HUD usa o desenho de recursos do VI:MP, que cada jogador ativa com `resource_drawing=1` enquanto for experimental.
- O pma-voice pode substituí-lo: dê `ensure` nele em vez deste.

```
ensure voice
```

## Français

Le chat vocal pour chaque joueur : appuyer pour parler, entendu par les joueurs proches, avec un HUD en bas à droite. VI:MP ne fait que transporter la voix (micro, relais du serveur, natives Mumble de FiveM) ; **cette ressource est le chat vocal** : sans elle, ou une autre ressource vocale comme pma-voice, aucun micro de joueur ne s'ouvre.

- Chaque joueur choisit son micro, ses haut-parleurs, le volume et la touche pour parler dans les Paramètres du launcher ou le menu F2 (N par défaut).
- `setr voice_range 15` : distance en mètres à laquelle on vous entend. `setr voice_hud off` : pas de HUD (dessinez le vôtre avec `GetVimpVoiceState()`).
- Le HUD utilise le dessin de ressources de VI:MP, que chaque joueur active avec `resource_drawing=1` tant qu'il est expérimental.
- pma-voice peut la remplacer : faites plutôt `ensure` de celle-ci.

```
ensure voice
```

## Deutsch

Sprachchat für jeden Spieler: Push-to-Talk, gehört von den Spielern in der Nähe, mit einem HUD unten rechts. VI:MP transportiert die Sprache nur (Mikrofon, Weiterleitung durch den Server, FiveMs Mumble-Natives); **diese Ressource ist der Sprachchat**: ohne sie oder eine andere Sprachressource wie pma-voice wird kein Mikrofon eines Spielers geöffnet.

- Jeder Spieler wählt Mikrofon, Lautsprecher, Lautstärke und Sprechtaste in den Einstellungen des Launchers oder im F2-Menü (standardmäßig N).
- `setr voice_range 15`: Meter, in denen man dich hört. `setr voice_hud off`: kein HUD (zeichne dein eigenes mit `GetVimpVoiceState()`).
- Das HUD nutzt das Ressourcen-Zeichnen von VI:MP, das jeder Spieler mit `resource_drawing=1` einschaltet, solange es experimentell ist.
- pma-voice kann sie ersetzen: stattdessen diese per `ensure` starten.

```
ensure voice
```
