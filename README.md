# Frost Grade

A cold, dithered duotone screen filter for Garry's Mod. Requires the March 2025 update (custom shader support).

The image is turned greyscale, darkened, given more contrast and a light frosted-glass scatter, then gradient-mapped from deep indigo through periwinkle to lavender white, with a soft glow on bright spots and a fixed crunchy dither. The colour follows where you look: every direction in the world has its own cold hue (green-blue, blue, violet), so you see a smooth gradient across the screen that slides as you turn.

Optional, off by default: strongly orange light (candles, fire) can keep a warm amber tint while everything else stays cold. Turn it on from Lua with `Material("effects/shaders/frostgrade"):SetFloat("$c0_z", 0.9)` (0 = off). `$c0_w` (default 0.55) sets how orange a pixel must be to count.

## Install
1. Download **frostgrade.zip** from the latest release, or get it from whoever sent it to you.
2. Extract it into **garrysmod** > **addons** in your Garry's Mod install, so you end up with `addons/frostgrade/lua/...`.
3. Restart Garry's Mod (shaders only load at startup).
4. Turn it on with `frostgrade_enabled 1` in the console, or **Spawn menu** > **Options** > **Frost Grade** > **Enable filter**. `frostgrade_enabled 0` turns it off. Settings are saved between sessions.

Addons installed as a folder work normally but don't appear in the in-game Addons menu, which only lists Workshop addons.

## Settings
| Console | Default | What it does |
|---|---|---|
| `frostgrade_enabled` | 0 | Filter on / off |
| `frostgrade_frost` | 0.051 | Frosted-glass strength (0-1) |
| `frostgrade_noise` | 0.15 | Dither / speckle amount (0-1) |
| `frostgrade_color` | 0.55 | Strength of the cold colour gradient (0-1) |
| `frostgrade_adapt` | 0.8 | Brightens dark maps automatically (0 = off, 1 = full). Dark maps still look darker than bright ones |

More values (darkening, contrast, colour levels, glow strength and size) are the `$c1`/`$c2` lines in `materials/effects/shaders/frostgrade.vmt`. Edit them and reload the map, no recompiling needed.

## Files
- `shaders/frostgrade_ps20b.hlsl`: the pixel shader (HLSL, Shader Model 2.0b)
- `shaders/common.hlsl`: shared screenspace shader definitions, from the [Milk Shader](https://github.com/AnalogFeelings/MilkShader) template
- `shaders/fxc/frostgrade_ps20b.vcs`: the compiled shader the game loads
- `materials/effects/shaders/frostgrade.vmt`: material that runs the shader over the screen
- `lua/autorun/client/frostgrade.lua`: console settings, Spawn menu page, passes view direction to the shader

## Building
1. Get [ShaderCompile](https://github.com/SCell555/ShaderCompile/releases/latest) and run, from the repository root:
   `ShaderCompile.exe /O 3 -ver 20b -shaderpath ./shaders frostgrade_ps20b.hlsl`
2. Copy `shaders/shaders/fxc/frostgrade_ps20b.vcs` to `shaders/fxc/`.
3. To pack for the Workshop: `gmad.exe create -folder <repository> -out frost_grade.gma` (gmad is in **GarrysMod** > **bin**). `addon.json` already leaves out the source files and the `shaders/shaders` folder, which newer GMod versions reject.
