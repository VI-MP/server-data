-- playerlist: hands the player list to this resource's page (html/). VI:MP sends it the players and shows and hides it
-- with the player's key; docs/UI.md of VI-MP/VI-MP says what it gets.
-- An older VI:MP does not have the function and keeps drawing the list itself: then the page stays empty.
if SetVimpInterfacePage then SetVimpInterfacePage('playerlist') end
