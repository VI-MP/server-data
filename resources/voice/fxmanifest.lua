fx_version 'cerulean'
game 'common'
lua54 'yes'
description 'Voice chat for every player: proximity voice, push to talk'

-- No script: while this resource runs, every player has VI:MP's voice chat (the client opens the microphone and
-- plays the others, the server relays the voice) and the voice icon. Stop it and nobody has voice: the server
-- relays nothing and no player's microphone is opened. docs/VOICE.md.
-- pma-voice also turns voice on (it says provide 'mumble-voip'), so a server running pma-voice needs no
-- `ensure voice`. A voice resource of your own: name it voice, or say provide 'voice'.
