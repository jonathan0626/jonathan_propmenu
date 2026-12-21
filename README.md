<picture>
  <source media="(max-width: 640px)" srcset="./docs/images/cover-mobile.webp">
  <img src="./docs/images/cover.webp" width="100%" alt="Prop Menu · FiveM">
</picture>

Inspect a prop in FiveM before placing it on your map. The preview runs locally for the ESX administrator who opened it.

<p align="center">
  <a href="#install">Install</a> &nbsp;·&nbsp;
  <a href="#controls">Controls</a> &nbsp;·&nbsp;
  <a href="#configure">Configure</a> &nbsp;·&nbsp;
  <a href="#verify">Verify</a>
</p>

<p align="center">
  <img width="53%" src="./docs/images/entry.webp" alt="Enter an object model by name">
  <img width="41%" src="./docs/images/controls.webp" alt="Countdown, camera shortcuts and rotate button">
</p>

## Install

1. Clone the resource into your server's `resources` directory.

   ```sh
   git clone https://github.com/jonathan0626/jonathan_propmenu.git
   ```

2. Start ESX Legacy before the menu in `server.cfg`.

   ```cfg
   ensure es_extended
   ensure jonathan_propmenu
   ```

3. Join with the ESX `admin` group. Stand in an open area, run `/propmenu`, enter `prop_chair_01a` and press **Enter**.

The client frames the model from its dimensions. It creates one local object with collisions off and keeps the camera pointed at its center. The preview leaves the player visible and makes no persistent map changes.

## Controls

| Input | Action |
| --- | --- |
| **W / S** | Move closer or farther away |
| **A / D** | Orbit left or right |
| **Q / E** | Lower or raise the camera |
| **旋轉 180°** | Turn the object around its center |
| **Esc** | Close the form, cancel a pending load or end the preview |

<details>
<summary>Original in-game screenshots</summary>

<p align="center">
  <img width="34%" src="./docs/images/menu-original.png" alt="Original model input at the airport">
  <img width="62%" src="./docs/images/preview-original.png" alt="Pallet chair shown in the original preview">
</p>

The airport screenshots show the original interface and a custom chair model. The panels above show the updated UI. Custom assets must already be streamed by your server.

</details>

## Configure

The [client settings](config.lua) use milliseconds.

| Setting | Default | Behavior |
| --- | ---: | --- |
| `MenuTimeoutMs` | 60,000 | Closes the input form after opening or a failed load |
| `LoadTimeoutMs` | 5,000 | Returns to the form if a model takes too long |
| `PreviewDurationMs` | 15,000 | Starts the countdown once the preview is visible |

Only object models with a bounding-box diagonal up to 10 m are supported. Vehicles and character models are rejected. Moving more than 3 m from the starting point, changing characters or stopping the resource ends the session.

If the interface reloads, an active preview resumes with the same camera and remaining time. Held movement keys are cleared. An interrupted model load returns to the form with the model name ready to retry.

The [server](server.lua) checks the ESX group before opening the menu. The [client](client.lua) releases the model, object, camera and input focus on exit. The [interface](html/script.js) sends key changes while the game updates motion each frame.

## Verify

Run with Lua 5.4 and Node.js 20 or later.

```sh
lua tests/run.lua
node --test tests/nui.test.cjs
```

These tests simulate the game and UI callbacks. On a development server, check a missing model, a cancelled load, a timed preview and a resource restart. Verify that the regular camera and input return each time.

<p align="center">
  <a href="https://github.com/jonathan0626#fivem-scripts"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/all-mobile.svg"><img width="100%" src="./docs/images/j-tech/all.svg" alt="J-Tech Scripts — All 12 FiveM scripts"></picture></a><br>
  <a href="https://github.com/jonathan0626/jonathan_object"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/object-mobile.svg"><img width="33.33%" src="./docs/images/j-tech/object.svg" alt="World Objects — Props and prompts"></picture></a><a href="https://github.com/jonathan0626/jonathan_npc"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/npc-mobile.svg"><img width="33.33%" src="./docs/images/j-tech/npc.svg" alt="Custom NPCs — Animations &amp; labels"></picture></a><a href="https://github.com/jonathan0626/jonathan_storage"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/storage-mobile.svg"><img width="33.33%" src="./docs/images/j-tech/storage.svg" alt="Linked Storage — One safe, many sites"></picture></a>
</p>
