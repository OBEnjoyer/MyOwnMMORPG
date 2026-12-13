# Bellwater villager

The local character and other players use one original skinned model. The
16-joint skeleton drives a 1.82 m villager with separate cloth, leather,
trim, face, hair and metal surfaces. The imported mesh has 19,312 triangles
before automatic level of detail. This is the first articulated character
pass. There is one body and hairstyle with color variation, and the face
does not yet animate independently.

[CharacterView](../../scripts/world/character_view.gd) instantiates the model,
assigns [woven and leather materials](../../../docs/materials.md) and uses
distance travelled to time the stride. It blends breathing, head turns,
mantle movement and two-joint limb poses. Fishing, foraging, cutting wood,
mining, workshop actions and the reed sprite encounter have distinct motion.
The server decides where players go and what they earn.

To rebuild the included GLB from the project root, use Python 3.10 or later
with the standard library. Playing the game needs no Python installation.

```sh
python client/assets/characters/source/build_villager.py
godot --headless --path client --import
godot --headless --path client --script res://assets/characters/check.gd
```

The check exercises the skin, material bindings, walking, idle recovery,
prop visibility and changes in hand position during each gathering activity.
For visual review, check running and crouching from several camera angles.
The mantle and coat are weighted geometry and can intersect at extreme poses.
