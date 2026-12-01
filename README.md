<p align="center">
  <a href="https://littleinfinity.itch.io/dvandva">
    <img src="https://github.com/user-attachments/assets/ad6c06ed-829c-4633-aa7d-e5547eaad14e"
         alt="The title street of Dvandva: a lamp flickers, and at a press of Shift Hyde stands where Jekyll stood"
         width="630">
  </a>
</p>

# Dvandva

**Case I: Jekyll and Hyde.** A deck-building card game for
[GitHub Game Off 2026](https://itch.io/jam/game-off-2026). Theme: **SHIFT**.

Play it in a browser: <https://littleinfinity.itch.io/dvandva>

You play as Dr Jekyll, and at times as Mr Hyde, and you shift between the two. Jekyll plays
Virtues and favours variety; Hyde plays Vices, favours repetition and scores more, but every
shift to Hyde puts more Vices in your deck. Survive five nights without the Vices coming to
outnumber the Virtues.

## How to play

The game's own book says all of this with pictures: **How to play** on the title, or F1 at any time.

- A night is three rounds, then dawn: the laboratory if you end it as Jekyll, the back alley
  if as Hyde, each with wares to buy for the nights to come.
- A round is won by reaching its target score in the plays it gives you.
- Choose cards from your hand and press PLAY. A play scores Impact × Scale: Impact is what the
  hand and its cards are worth, and Scale multiplies it. The symbols on the cards you play
  make the hand.
- DISCARD swaps the chosen cards for new ones from your deck, a few times a round.
- The draught makes you Hyde; salt brings Jekyll back. Restraint fills with every play of
  Jekyll's, and when it is full Hyde takes over unasked.
- If the last play of a round falls short, Hyde rescues it, and turns Virtues you hold to Vices.
- The run is lost if Vices outnumber Virtues in your deck when a round ends.

## Controls

The whole game can be played with the mouse: click a card to choose it or put it back, and
click the buttons. Hold the pointer over anything on the table for a note on what it is.

| Key | What it does |
|---|---|
| Shift | On the title: begin |
| 1 to 9, 0 | Choose the card at that place in the hand, or put it back |
| Enter | Play the chosen cards |
| D | Discard the chosen cards |
| Q | Drink the draught (become Hyde) |
| S | Take salt (return to Jekyll) |
| Esc | Put every chosen card back; close a sheet or the book |
| 1 to 3 | Take one of the cards offered as a reward (0 or Esc takes none) |
| Any key or a click | Go on from a notice |
| F1 | How to play (arrow keys turn its pages) |
| F2 | Settings: volume, full screen, reduced flashes, story and hover notes |

A run is kept after every move: close the game and **Resume** on the title takes it up again.

## Getting the source

Pictures, meshes, audio and fonts are kept in [Git LFS](https://git-lfs.com) (the file types
are listed in `.gitattributes`). Install it before cloning, or the game's pictures come down as
small text pointers and nothing draws:

```sh
git lfs install    # once per machine
git clone https://github.com/madki/hyde.git
```

In a clone made without it, run `git lfs install` and then `git lfs pull`. New files of those
types go into LFS on `git add` with nothing more to do.

## Running

- Desktop: open the project in [Godot 4.7](https://godotengine.org) and press Play.
- Web: `tools/export_web.sh`, then `tools/serve_web.sh` and open <http://localhost:8060>
  (needs the Godot 4.7.2 web export templates installed).

## Play data

An exported build of the game sends how each run went to the game's own server, to help
balance it. What is sent: the game's version, the run's seed and rule numbers, the moves
played, how long the run took, and a random id for the player and one for the run, both made
on the machine. Nothing personal is sent: no name, no address, nothing typed, and nothing
about the machine but its kind (Web, Windows and so on).

The rule numbers a new run begins with come from the same server, so that the balance can be
changed without a new build; when it does not answer, the game's own numbers are used. That
question carries the game's version and nothing else, and nothing in the game waits for it.

To turn sending off, switch off **Send play data** in Settings: nothing more is sent, and
the runs' logs and the player's id kept on the machine are removed. Run from the editor or
from the command-line tools here, the game sends nothing and asks nothing.

## Development setup (optional)

The game needs nothing beyond Godot. For AI-assisted development with Claude
Code, the [godot-mcp](https://github.com/satelliteoflove/godot-mcp) editor
plugin lets the assistant take screenshots, read the error log and run the
game through the open editor. It is not committed to this repository.

1. Close the Godot editor.
2. Run `tools/install_mcp.sh` (needs Node.js for `npx`). It downloads a pinned
   version of the plugin into `addons/godot_mcp/`, enables it in
   `project.godot`, writes the server definition to `.mcp.json` and approves
   it in `.claude/settings.local.json`. All of these are ignored by git, and a
   git filter keeps the plugin's `project.godot` entries out of commits.
3. Open the project in Godot, then start (or restart) Claude Code in this
   folder.

To update, change `VERSION` in the script and run it again. To remove it,
delete `addons/godot_mcp/` and `.mcp.json`, then run `git checkout project.godot`.

Other scripts: `tools/check.sh` reports script and scene errors headlessly;
`tools/shot.sh /abs/path.png [res://scene.tscn]` saves a screenshot of the running game, or of one screen of it.

## How it was made

- **Code:** written with AI assistance (Claude Code).
- **Art:** public domain (CC0), Creative Commons Attribution (CC BY 4.0), or generated
  procedurally in code, except the figure of Jekyll, which is rendered from a bought model
  that is not in this repository. No AI-generated art.
- **Sound:** the music is CC BY 4.0. Most sound effects are made from a licensed sound
  library and are in the game build but not in this repository: a clone plays only the few
  CC0 sounds in `audio/sfx/`, and the rest are silent. No AI-generated audio.
- Attribution for all third-party assets is in [CREDITS.md](CREDITS.md).

## Licence

Source-available, all rights reserved. The source is public so the game can be
viewed and evaluated; it may not be copied, modified, redistributed or reused
without permission. See [LICENSE](LICENSE). Third-party components keep their
own licences, listed in [CREDITS.md](CREDITS.md).

## Jam rules

A summary of the jam rules and the submission checklist is in [docs/JAM_RULES.md](docs/JAM_RULES.md).
