# Wolfenstein (2009) Auto Splitter

A [LiveSplit](https://livesplit.org/) script for the Windows single-player campaign. The same ASL file supports the original game and Enhanced Engine. It starts the timer during the Train Station intro and pauses **Game Time** during loading screens, mission results, videos and the gaps between those events.

[Get the ASL script](./Wolfenstein_2009_splitterrework.asl) · [Mission setup](#mission-splits) · [Troubleshooting](#troubleshooting)

## Installation

1. Open [Wolfenstein_2009_splitterrework.asl](./Wolfenstein_2009_splitterrework.asl) on GitHub and select **Download raw file**. Save it somewhere permanent.
2. In LiveSplit, open your splits or create a run in **Edit Splits**.
3. Right-click LiveSplit and choose **Edit Layout → + → Control → Scriptable Auto Splitter**.
4. Double-click **Scriptable Auto Splitter**, select **Browse**, then choose the downloaded file. Keep **Start** and **Split** enabled for automatic timing and splits.
5. Accept the **Game Time** prompt if it appears. Choose a split mode below, then save the layout.

Use one instance of the splitter. If you already activated it through **Edit Splits**, configure it there or deactivate it before adding the layout component.

## Auto Reset

The **Reset** checkbox next to **Start** and **Split** is enabled by default. It resets a running or paused attempt once when the new campaign intro starts playing (`wolf_campaign_start_vo_<language>.bik`). The language and installation folder can vary.

Returning to the main menu, losing the game process or loading a save keeps your attempt intact. If LiveSplit reconnects while the intro is already playing, it ignores that playback. With **Start** enabled, the next attempt starts on the separate Train Station intro.

Uncheck **Reset** to reset manually. Load removal and automatic splits still work.

## Mission splits

Turn on **Enable splits → Split on missions only**. Leave **Split on collectibles only** off.

Each checked name marks the **end** of a segment. For example, uncheck **Castle** and keep **Castle Top** checked to time both sections together. LiveSplit skips the transition between them and splits when Castle Top ends. Load removal still works throughout.

| Segment you want | Uncheck | Keep checked |
| --- | --- | --- |
| Farm + Caverns | Farm | Caverns |
| Castle + Castle Top | Castle | Castle Top |
| Airfield | Airfield West | Airfield East |

All 13 main sections are checked by default. Applying all three changes gives you **10 segments** in this order.

```text
Train Station
Dig Site
Church
Farm + Caverns
Hospital
Cannery
Castle + Castle Top
Airfield
Zeppelin
Hans
```

**Match your LiveSplit segments to your settings.** The script sends a split when an enabled section ends. It does not rename, add or delete rows in your splits file. Keep **Hans** checked to finish on the final mission.

- **Side missions** — turn on **Include side missions**, then choose Warehouse, SS Headquarters, Officer's House, SS Paranormal Base or Radio Tower. Place the selected missions in your route order.
- **Hub travel and replays** — traveling through Midtown, entering the tavern or warping to a mission does not advance this mode. Each completed section counts at most once per attempt.

## Other split modes

| Goal | Settings under **Enable splits** |
| --- | --- |
| Split on results and map changes | Leave both **only** modes off. **Split on every map change** is on by default. |
| Skip departures from hubs | Under **Split on every map change**, disable **Split when leaving a hub**. |
| Skip transitions between level sections | Disable **Split between level sections**. |
| Split on results without map transitions | Leave both **only** modes off and disable **Split on every map change**. |
| Split once per collectible | Enable **Split on collectibles only**. This overrides mission and map splits. |

Map mode excludes tavern and main-menu travel, along with map changes into Zeppelin and Black Sun. Mission mode has its own rules for those final sections.

### Collectibles and coordinates

A fresh campaign has **383 collectible splits** — 260 Gold, 100 Intel and 23 Tomes. If several counters increase together, the script queues one split per pickup. Loading an older save keeps the highest count reached for each type. Picking up a replacement only produces a split once that count exceeds its previous high.

Under **Counters**, enable **Show collectible counters**, **Show X, Y and Z coordinates**, or both. These displays work independently of the split mode. Coordinates update during active gameplay.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| The timer keeps counting during loads | Make sure the timer displays **Game Time**. Real Time continues during loads. |
| The wrong segment is highlighted | Match the rows in **Edit Splits** to the enabled mission ends. Check for a second splitter in **Edit Layout** or **Edit Splits**. |
| A mission does not split | Check **Split**, **Enable splits**, the mission checkbox and its parent. Turn off collectible-only mode. Replaying a completed section will not split again. |
| The timer did not start after loading a save | Auto Start uses the Train Station intro. Start manually for mid-run testing. |
| New Game does not reset the timer | Check **Reset** and make sure the campaign intro plays. If you skip the video entirely, use your LiveSplit reset hotkey. |

