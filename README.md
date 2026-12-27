Dividing Slash for Ascendance Backport 0.2.3, a REFramework script for Monster Hunter Wilds.

While Ascendance's Boost is on, the Long Sword's Spirit Blade III becomes Monster Hunter Rise's Dividing Slash, with full action guide support. The "Always, not only during Boost" option makes it replace Spirit Blade III all the time.

It needs Ascendance Backport 0.9.0 (https://github.com/cerroverb/Ascendance-Backport) and REFramework. This repository holds the script. The animation, action guide and text files are game data and come only in the Nexus download: https://www.nexusmods.com/monsterhunterwilds/mods/5665

Based on Long Sword Boost by Lettucee02Tq (Nexus mod 5231). I liked having Dividing Slash replace Spirit Blade III when boosted, so I rebuilt it on Ascendance Backport with none of Long Sword Boost's code. I use the same animation converted from Rise, with my fix so the forward version moves forward, and the timings come from Rise's own files.

The move works like this:
- Standing version, or the forward version with the stick held. Out of Spirit Blade III's charge the charged versions play.
- Follow-ups open at Rise's frame 40 (68 forward): Spirit Roundslash on a tap, Spirit Charge on a hold, Spirit Blade I, dodges and Foresight Slash.
- With Focus on a target ahead, the forward version steers toward it and steps a little further.
- The Damage option "Rise" gives the cut Rise's motion value 30. "Spirit Blade III" keeps the game's own values.

To install, extract the Nexus download into the game folder after Ascendance, or use Fluffy Mod Manager. The action guide entries are added while the game runs from the mod's own files, so nothing of Ascendance's is replaced and an Ascendance update does not remove them. The settings are in the REFramework menu under "Dividing Slash (Ascendance)".

The script is under the MIT license (see LICENSE). The animation, converted from Rise, and the game's and Ascendance's data in the guide files are not covered.
