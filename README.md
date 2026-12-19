# Dividing Slash for Ascendance, 0.2

Add-on for Ascendance 0.9.0 (LumineBot/Ascendance). During Ascendance's Boost, or always with the option, Spirit Blade III becomes Monster Hunter Rise's Dividing Slash, with full action guide support. Based on Long Sword Boost by Lettucee02Tq (Nexus mod 5231). While playing Long Sword Boost I really liked having Dividing Slash replace Spirit Blade III when boosted, so I built my own version on Ascendance Backport, and later on Ascendance in retail when it comes out, since Ascendance Backport is the open beta's own code. This version is rebuilt from scratch and contains none of Long Sword Boost's code. I use the same animation converted from Rise, with my fix so the forward version moves forward, and every timing event in that animation was rebuilt from Rise's own files.

This repository holds the script. The animation, action guide and text files are game data and come only in the Nexus download: https://www.nexusmods.com/monsterhunterwilds/mods/5665

## What the move does

- Trigger: Spirit Blade III (Wp03 action 2/12, cKijinSlash3) while Ascendance's Boost is on (`boost.condition == boost.ON`), or with "Always, not only during Boost".
- Standing version, or the forward version when the stick is held as Spirit Blade III starts. Out of Spirit Blade III's charge (native motion 20/320) the game is asked for its slash at once, and the charged clips play.
- Clips (bank 9360, `asc_dividing/motion/asc_dividing_v1.motbank`): 0 standing, 1 forward, 2 charged standing, 3 charged forward. Blend in 10 frames, charged forward 16.
- Timings: standing ignites at 22, follow-ups from 40, Focus actions held until 140. Forward ignites at 50, follow-ups from 68, Focus actions held until 168. A press is kept from Rise's input window on (8 frames before the follow-ups, Foresight 10, sheathes 16); an earlier one is dropped.
- Presses during the move are kept and given to the game when the follow-ups open. Spirit button held 0.18 s gives Spirit Charge, a tap gives Spirit Roundslash. A press made before the buffer opens blocks its button until the next press.
- Focus steering (forward version): turns to the stick at the start, then toward the Focus aim at up to 12 degrees a frame.
- Focus reach: with Focus on a damageable target ahead, the step goes up to 1.5 m further and stops 1.75 m before the target (standing frames 22-35, forward 0-50).
- Damage (menu option): "Rise" (default) gives the cut Rise's motion value 30 (Rise's `longsword.rcol` set 28, one value whatever the Spirit Gauge). The game gives it 19, or 34 with a full gauge, halved with an empty gauge. "Spirit Blade III" keeps the game's own values. Sharpness use is the game's in both.
- Arm effect: Ascendance's `bracer.effect("PL_GAUNTLET_BOOST_TRIGGER")` at the ignite frame while Boost is on.
- Menu (REFramework, "Dividing Slash (Ascendance)"): Enabled, "Always, not only during Boost". Settings: `reframework/data/ascendance_dividing_slash.json` (same file as 1.1).
- Uses Ascendance's hunter snapshot (`core.player`), `core.attach_bank` (shared mode), `core.keep`, `core.live_action`, its Boost state and its bracer effect. Does nothing while Ascendance is off.

## License

MIT for the script and the build tools (see LICENSE). The source code is in the download under the MIT license, so anyone who wants to convert it, for example to work without Ascendance, is free to. The animation, converted from Rise, and the game's and Ascendance's data in the guide files are not covered.

## Action Guide

Dividing Slash has a guide id of its own, as Ascendance's and Surge's moves do. The game reads one id per move: `app.GUIActionGuideParamGetter.getConvertPLActionGuideID` converts the current move's id, and the name, the next-move rows, the green move name and the training log all come from the converted id. The script converts there, and nowhere else:
- Spirit Blade III (-1476255872) becomes 96030000 while Dividing Slash runs;
- each move that leads into Spirit Blade III becomes its variant (96030001-96030011, `GUIDE_VARIANTS`) while the press would give Dividing Slash. A variant has the move's own name and rows, with Dividing Slash in place of Spirit Blade III.

The rows and names are in Ascendance's two Long Sword guide files (`tools/build_guide.py`). The training log only takes a move that a row of the move before it leads to, so every row into a move with a variant has a hidden (view 0) twin into the variant, as the beta's own Boost rows do. Ascendance's hide rules for a move also apply to its variant (`guide.share_rules`). With Boost off (and Always off) no id is converted, and every surface is the game's own.

The text itself is one entry in the Long Sword guide text file (`tools/build_text.py`, GUID baccc785-98ff-49b0-9b76-7bcf7e3c7b2d), in Rise's own words from `hn_weaponcontrolsmsg` (HN_WeaponControlsMsg_skill_LongSword_22). Rise has no Thai text, so Thai shows "Dividing Slash".

These three files are Ascendance's. Each built file is Ascendance's file plus the entries above, so it replaces Ascendance's copy. After every Ascendance update, run both builds again on the new files and install the results after Ascendance. If the build prints a different `GUIDE_VARIANTS`, copy it into the script.

1.1 also renamed Ascendance's ids 20352 and 4982. Those are Boosted Crescent Slash (WP03_EXP_BOOST_BESIDE), not Spirit Blade III, so 0.2 leaves them alone.

## Build

- Text: `python -I tools/build_text.py <mh-modding-tools>/action-guide "<Wilds>/natives/STM/GameDesign/Text/Excel_Action/actionguidedatanametext_wp03.msg.23" natives/STM/GameDesign/Text/Excel_Action/actionguidedatanametext_wp03.msg.23`
- Guide rows and names: `python -I tools/build_guide.py <mh-modding-tools>/action-guide <rszmhwilds.json> "<Wilds>/natives/STM/GameDesign/Common/Player/ActionGuide" .` (writes `natives/STM/GameDesign/Common/Player/ActionGuide/actionguidedata_wp03.user.3` and `actionguidedata_wp03name.user.3`, and prints `GUIDE_VARIANTS`)
- Animations: the bones are the same animation converted from Rise as in Long Sword Boost v7, with my forward root motion fix, packaged as `asc_dividing_v1`; a copy as packaged is in `anim/work/packaged/lsb_events/`. Their events are rewritten from Rise: `python anim/tools/build_events.py "<extracted wp03_00.motlist.992>"` (needs `anim/tools/motport` built: `dotnet build -c Release -p:REELIB=<REE-Lib.csproj>`). It takes the game's own Spirit Blade III clips (motion 212) as the tracks and moves every key to the frame below. No event track of LSB's is used.

## Install (game closed)

| From 0.2 | To the Wilds folder |
|---|---|
| `reframework/autorun/ascendance_dividing_slash.lua` | `reframework/autorun/` (replaces 1.1) |
| `natives/STM/asc_dividing/motion/asc_dividing_v1.motlist.992` and `.motbank.4` | `natives/STM/asc_dividing/motion/` |
| `natives/STM/GameDesign/Text/Excel_Action/actionguidedatanametext_wp03.msg.23` | same path (replaces Ascendance's) |
| `natives/STM/GameDesign/Common/Player/ActionGuide/actionguidedata_wp03.user.3` and `actionguidedata_wp03name.user.3` | same path (replace Ascendance's) |

## Clip events

Rise sources: `natives/stm/player/mot/plw_longsword_100.motlist.528`, `player/fsm/longsword/longsword.motfsm2` (node atk_111, attack name 50), `player/hit/longsword.rcol` (set 28). Rise always plays 111 from frame 22, after 315/316 (or 335 from 19); the standing clip is 111 from frame 0, so its frames are 111's. Forward = 317, 316 from 16, 111 from 22: 111 frame f is forward frame f + 28. The rcol and command frames are read as motion frames: only then do they fall on the swing (sword tip fastest at 111 frames 21-33).

| Event | LSB v7 (standing / forward) | Rise (standing / forward) | Same? | 0.2 writes |
|---|---|---|---|---|
| Hits | 1, set 12 | 1 (hit 28, no repeats) | yes | 1, set 12 |
| Hit frames | 26-34 / 54-62 | 23-34 / 51-62 (start delay 23, 12 frames) | start no, end yes | Rise |
| Follow-ups open | 42 / 70 | 40 / 68 (StartFrame 40, every command) | no | Rise |
| Input kept before that | from 0 | dodge, Spirit Blade I, fade slashes 8; Foresight 10; Special Sheathe 16 | no | Rise; Wilds-only Spirit Thrust and Focus Strike 8, Rise's usual |
| Overhead Slash, Thrust | from 42 | no command out of atk_111 | no | none |
| Spirit Blade I, Spirit Charge | from 42 | 40 (same press) | no | Rise |
| Free to move | 139.07 / 167.07 | end of motion (atk_wait) | no | 140 / 168: Rise's end less Spirit Blade III's own 6-frame lead (194 of 200) |
| Turning (`_AimTurnRate`) | 1 to 0 over the whole clip | turn only on entering (StateInitOption) | no | 1 to 0 by the end of the cut (35 / 63), as 212 ends with its last cut |
| Super armour | whole clip | to 100 / 128 (child state 非SA at 100) | no | Rise |
| Action phase 2 / 3 | 29 / 42 | none (Wilds only) | - | 26 / 40, 54 / 68: 212's places (cut + 3, follow-ups) |
| Ground direction (`_AdjustGroundDir`) | to 100.93 | slope IK full to 90, none from 118 | no | to 104 / 132, the middle |
| Distance scaling (MotTransScale) | dropped | none | yes | dropped |
| Cut effect (2-24, 2-100) | 32 / 60 | SetEffect element 17 at 26 | no | 26 / 54 |
| Slash mark angle | 263 | horizontal cut, 3-9 degrees | yes | 263, from a fit on 212's three cuts (angle = 268 - cut direction) |
| Swing sound (3896955538) | 24 / 52 | swing sound at 18 | no | 18 / 46; its follow-up 8 later as in 212 |
| First cut's swing (114982064) | 20 / 48 | one cut only | no | dropped |
| Trails, other effects, feet, face | 212's, stretched | none of their own | - | 212's keys kept at their distance to the cut, later ones stretched to the clip's end; the first two cuts' dust dropped |

Open questions from this table: the dropped Overhead Slash and Thrust follow-ups (Rise has none), the Wilds-only follow-ups placed at Rise's usual frames, and `ATTACK_SP_00_01` taken as a sheathe chord (16 frames).

## Status

- Checked without the game: Lua syntax (Lua 5.5 parser), the script loads and installs its 13 hooks under mocked REFramework calls, the text file reparses with all of Ascendance's entries unchanged.
- Clips: rebuilt file reloads, every event at the frame in the table (`anim/work/v2_events_raw.txt`), bone and root poses identical to the packaged v7 clips on every frame of all four motions.
- Retail game, 2026-12-19: Boost on gives clips 0/1, out of the charge 2/3; Boost off, Enabled off give Spirit Blade III; Always gives Dividing Slash without Boost. Roundslash, Spirit Charge and dodge follow-ups at 40 (68 forward). Field rows, green move name, training log ("Spirit Blade I > Spirit Blade II > Dividing Slash", and "... > Spirit Charge > Dividing Slash") read "Dividing Slash" with Boost, Spirit Blade III without. No frames over 35 ms.
