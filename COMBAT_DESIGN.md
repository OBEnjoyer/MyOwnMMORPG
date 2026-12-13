# The reed sprite

In Bellwater, a sprite imitates the old ferry bell.
It invites one visitor at a time to hold a tune against its pulses.
The server handles timing and outcomes. Press **B** to issue a challenge.
The sprite [glows gold](docs/screenshots/bellwater-sprite.png) during its
guard window. Click **Guard now** or press **Space** once per pulse.

## Rules

The sprite hovers over open ground at (13,10). A challenge walks the player
to a cardinal neighbor. The first player to engage claims the encounter.
Walking away, stopping or disconnecting releases it without a reward.

| Event | Server outcome |
| --- | --- |
| Start | Sprite has 8 HP, player has 6 HP |
| Every 4 ticks | Player strikes for 1, or 2 with a bellmaker's badge |
| Every 8 ticks | Sprite pulses for 2 unless guarded. A decisive player strike resolves first |
| Final 4 ticks before a pulse, 5 at Harmony level 2 | Guard becomes available for that pulse only |
| Player wins | One chime, 25 Harmony XP and a shared 12-second rest |
| Sprite wins | Return to the square at (10,8) with all belongings |

Without the badge, one timed guard is sufficient to win in eight seconds.
With the badge, an uninterrupted encounter takes four seconds. A defeat
resets the encounter. This tests an alternate route to a first win while
giving crafting a use. The [catalog](server/game/content/bellwater.json)
holds the values. The creature stays in place for this encounter.

## Network and persistence

Send `{"type":"challenge","id":"reed"}` and `{"type":"guard"}`. A snapshot's
`encounter` includes the sprite definition and `phase` (ready, duel or rest),
`opponent`, `hp`, `player_hp`, `pulse_in` in ticks, `guarding` and `rest_ms`.
The active player's action is `duel`. The winner sees `inventory.chime`
and `xp.harmony`. A save transaction records the chime, XP and rest timer.
Mid-duel health is transient. A restart cancels an unfinished encounter.

Run `go test ./... -run 'Sprite|Guard|Encounter'`. The suite covers invalid
timing, range, gear, two claimants, spectator input, defeat, disconnection,
save failure, a forged damage field, victory and reloading a resting sprite.
