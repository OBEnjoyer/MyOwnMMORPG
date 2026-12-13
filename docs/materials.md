# Bellwater surface materials

All eleven materials use [ambientCG](https://ambientcg.com/) textures by Lennart Demes under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). See the [source license](https://ambientcg.com/license). The files come from each asset’s 1K JPG archive. The project uses the original Color, NormalGL and Roughness images, renamed to `albedo.jpg`, `normal.jpg` and `roughness.jpg`. No download is necessary at runtime.

| Godot resource | Intended surface | Source |
| --- | --- | --- |
| [grass.tres](../client/assets/materials/grass.tres) | Meadow and grassy verges | [Grass007](https://ambientcg.com/view?id=Grass007) |
| [earth.tres](../client/assets/materials/earth.tres) | Woodland floor and paths | [Ground085](https://ambientcg.com/view?id=Ground085) |
| [cobble.tres](../client/assets/materials/cobble.tres) | Mossy paving | [PavingStones138](https://ambientcg.com/view?id=PavingStones138) |
| [rock.tres](../client/assets/materials/rock.tres) | Moss-speckled river rock | [Rock040](https://ambientcg.com/view?id=Rock040) |
| [timber.tres](../client/assets/materials/timber.tres) | Weathered joinery | [Wood036](https://ambientcg.com/view?id=Wood036) |
| [bark.tres](../client/assets/materials/bark.tres) | Oak trunks | [Bark012](https://ambientcg.com/view?id=Bark012) |
| [masonry.tres](../client/assets/materials/masonry.tres) | Old stone walls | [Bricks100](https://ambientcg.com/view?id=Bricks100) |
| [plaster.tres](../client/assets/materials/plaster.tres) | Lime plaster | [Plaster006](https://ambientcg.com/view?id=Plaster006) |
| [slate.tres](../client/assets/materials/slate.tres) | Slate shingles | [RoofingTiles001](https://ambientcg.com/view?id=RoofingTiles001) |
| [linen.tres](../client/assets/materials/linen.tres) | Woven clothing (wool, tintable) | [Fabric032](https://ambientcg.com/view?id=Fabric032) |
| [leather.tres](../client/assets/materials/leather.tres) | Gloves and boots | [Leather002](https://ambientcg.com/view?id=Leather002) |

## Using the library

Load `res://assets/materials/<name>.tres` on a mesh. Local triplanar projection keeps the texture attached to moving parts. For adjacent patches of continuous terrain, use a shared coordinate origin or enable world triplanar projection. When changing the tint or grain direction on one object, duplicate its material first. The preset repeat scales are artistic choices for Bellwater.

The included Godot import settings enable mipmaps and GPU texture compression. Normal maps use OpenGL orientation. To verify the materials after importing, run these commands from the repository root with Godot 4.8.

```sh
godot --headless --path client --import
godot --headless --path client --script res://assets/materials/check.gd
```
