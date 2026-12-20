# team-pings

Optional rally markers for small teams on a VI:MP server. `/teamping` marks **your latest position as known to the server**, not your camera target or waypoint. Players with exactly one matching team ACE and in your current routing bucket see the marker, including you. It does not change anyone's waypoint.

## Setup

This resource is not started by the example server. Give each approved team member exactly one team group, using their real VI:MP server identifier in `server.cfg`, then start the resource:

```cfg
add_ace group.teampings-red teampings.team.red allow
add_ace group.teampings-blue teampings.team.blue allow
# Use the player's real identifier, confirmed via the server's admin tooling.
add_principal identifier.license:EXAMPLE group.teampings-red
ensure team-pings
```

Team names and limits are in the server-only `config.lua`. Players without a team ACE, or with two team ACEs, cannot send or receive pings. Staff granted a broad ACE may need a narrower rule to participate. Team selection is controlled by the server, not the `pvp` resource's `/team` command.

By default a ping lasts seven seconds, one per team and bucket. Each player can request once every four seconds; a team can replace its active marker at most once per second. Switching team or routing bucket, disconnecting, expiring or stopping the resource clears the current marker. New members do not receive old locations. The server sends only a one-off coordinate to the recipients in scope, not a trail or the identities of other team members.

## Compatibility

Requires GTA VI build 1.0.2.1 and VI:MP's `BlipAddForCoords` and `RemoveBlip` bindings. Unsupported client builds do not draw a marker. This does not change player blips, global blips, radar settings or waypoint state.

Before enabling on a live server, test in game with two team members in one bucket, a different team, and a team member in a different bucket. Verify that only the intended team sees one marker, a previous waypoint remains intact, and expiry, replacement, team changes and resource shutdown all remove the marker. No in-game certification is claimed here.
