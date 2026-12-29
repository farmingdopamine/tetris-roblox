# Pieces and levels

`src/shared/LevelData.luau` is the source of truth for the piece palette and
automatic fall speed. The game uses the seven standard tetrominoes: I, O, T, S,
Z, J, and L. Each `Cells` entry is an `{ x, y }` pair, zero-based from the
upper-left corner of the piece's tight bounding box. Every piece has four
cells. Rotation and wall kicks are handled by the physics layer.

## Spawn shapes and colors

`#` marks a filled cell and `.` an empty cell. The RGB values match the
`Color` arrays in `LevelData.Pieces`.

| Piece | Shape | RGB |
| --- | --- | --- |
| I | `####` | `(0, 255, 255)` |
| O | `##`<br>`##` | `(255, 255, 0)` |
| T | `.#.`<br>`###` | `(160, 0, 240)` |
| S | `.##`<br>`##.` | `(0, 255, 0)` |
| Z | `##.`<br>`.##` | `(255, 0, 0)` |
| J | `#..`<br>`###` | `(0, 0, 255)` |
| L | `..#`<br>`###` | `(255, 165, 0)` |

## Level progression

Play starts at level 0. Each 10 cleared lines raises the level by one, through
level 20. `GetLevelForLines(lines)` returns that level, capped at 20.
`GetLevel(level)` returns the clamped level record, including its cumulative
`LinesRequired` threshold (`level * 10`) and gravity values. Level 20 is reached
at 200 cleared lines, and its `LinesRequired` value is 200.

Gravity values use a 60 Hz simulation frame: `GravityFrames` is the number of
frames between downward cells, and `GravityCellsPerSecond` is the equivalent
rate. The frame intervals for levels 0 through 20 are:

| Levels | Frames per cell |
| --- | ---: |
| 0–9 | 48, 43, 38, 33, 28, 23, 18, 13, 8, 6 |
| 10–20 | 5, 5, 5, 4, 4, 4, 3, 3, 3, 2, 1 |

Level 20 is capped at one cell per frame (1G). At that level, no further level
increase is returned by `GetLevelForLines`.
