# Tetris Roblox architecture

Single-player block puzzle with deterministic pieces, gravity, line clears, combos, and hold/next queues. Pure shared modules own gameplay; client modules own presentation and input.

## Modules

- `src/shared/Config.luau`: tuning constants.
- `src/shared/LevelData.luau`: piece shapes, colors, and level progression.
- `src/shared/Physics.luau`: grid movement and collision helpers.
- `src/shared/Simulation.luau`: deterministic Tetris state machine.
- `src/client/Game.client.luau`: composition root.
- `src/client/WorldView.luau`: board, lighting, camera, effects.
- `src/client/EntityView.luau`: blocks, ghosts, particles, effects.
- `src/client/HudView.luau`: score, level, lines, hold/next, pause UI.
- `src/client/Input.luau`: keyboard, touch, gamepad.
- `src/client/Audio.luau`: music and sound cues.

Agents must only edit assigned files and run targeted checks where possible.
