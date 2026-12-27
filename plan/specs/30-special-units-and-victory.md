# Special Units and Victory

Status: **ready**. Decisions come from the Q&A with the game designer; changes go through `specs/95-open-questions.md`. Each rule has a stable ID (`RELIC-NN`).

## 1. The 8 special units: relics
- **RELIC-01** The 8 special units are **relics: huge statues of the gods of war from different mythologies** (decision 96). Each relic is one of the available statues, drawn at random when the battle starts and kept until it ends, on a plinth in its owner's colour (decision 273). Detailed lore is to be written.
- **RELIC-02** They are placed on solid ground when a battle starts, a floating island included (decision 216).
- **RELIC-03** They are **movable objects**, but move very slowly and are too big to be carried by a transport.
- **RELIC-04** They are different from radios (radios are purchasable units that relay scout information).
- **RELIC-30** **Relics hide in the fog of war** (decision 274): a section sees a relic only while it is out of its fog of war, so players explore the map to find the relics (MAP-49).

## 2. Capture (decision 97)
- **RELIC-05** **Any unit within the capture radius** of a relic can start a **capture action**, if capturing is one of its actions (decision 132). It needs a **team pot of 50 AP**: any unit inside the radius adds **5 AP** per capture action, as often as it likes (decision 170). The contribution that **fills the pot captures the relic**, at once: there is no capture duration (decision 251).
- **RELIC-06** A capture is **blocked while enemy units are within the same radius**. Defenders can therefore protect a relic by standing next to it.
- **RELIC-07** **Every unit inside the radius counts**, whatever its state: carried, flying, offline or passive. (Stored units are not on the map.) An owner's offline units still block a capture.
- **RELIC-08** If an enemy enters the radius during a capture, the capture stops and **its pot is lost**: the pot is the capture's progress (exception to decision 67, decisions 170, 251). A capture is under way from the first AP in the pot, even while no unit of its team is inside the radius (decision 176). Otherwise the progress belongs to the team (RELIC-29).
- **RELIC-09** Pot size, contribution and radius (default **30 m**) are **battle settings** (`data/battle.yaml`).
- **RELIC-10** When a relic changes owner, the **previous owner team is alerted** at once: its players connected to the battle at once, the others when they next connect (decision 233).
- **RELIC-11** Once captured, the relic is **owned** by the capturing team until another team captures it.
- **RELIC-12** No protection time after a capture: a relic can be retaken as soon as no enemy of the attacker is near.
- **RELIC-29** **Capture progress belongs to the team** (decision 140). When the capturing unit leaves the radius or dies, another unit of its team inside the radius can resume by adding to the pot (COMBAT-07, COMBAT-09).

## 3. Benefits
- **RELIC-13** Owning a relic gives **nothing besides the victory timer**. It is a pure objective: no income, vision or combat bonus.

## 4. Victory
- **RELIC-14** A battle ends when only one HQ remains, OR when one team owns **5 of the 8 relics for 24 hours**. Values: `victory` in `data/battle.yaml`.
- **RELIC-15** **The 24-hour timer resets fully** as soon as the team drops below 5 relics, even for a moment.
- **RELIC-16** The **countdown is visible** (decision 100).
- **RELIC-17** No tie is possible: with 8 relics, only one team can hold 5 at a time.
- **RELIC-18** With a full reset, attackers need only one successful capture to reset 24 hours of holding. The designer accepts this; no special playtest is planned (decision 100).

## 5. Movement of relics
- **RELIC-19** A relic moves only when it is **pushed** by units of the team that **controls** it (owns it). It moves very slowly.
- **RELIC-20** A relic **cannot fly** and **cannot cross water, forests, towns, mountains or walls**. These are obstacles for relics (decision 175).
- **RELIC-21** Consequence: engineers can **block a relic's path by building walls**, and roads/open ground become the relic routes.
- **RELIC-22** A relic **can fall from a floating island** when pushed over its edge (decision 46d, confirmed by decision 117). It lands intact below, keeps its owner and **kills the units under it** (decision 138).
- **RELIC-23** A relic **crushes units in its path if it is pushed hard enough**.

- **RELIC-24** **Push** (decisions 98, 138, 171, 175): at least **10 pushers** that can push (`push` in their actions); the relic then moves at a **fixed speed** of **5 m per hour** (`push.speed_m_per_h`). Each metre pushed costs **10 AP** from the team's **push pot** (`push.pot_ap_per_m`), times the **ground and slope** multipliers of the `push` profile (`data/terrain.yaml`): mud and sand cost more, a road less, uphill more and downhill less (signed, decision 133). Pushers add **5 AP** per action to the pot, as often as they like. Each relic has **one push pot**, for the team that owns it. A partly filled pot stays until it is used up; it **empties** when another team captures the relic or when the relic **falls** from a floating island (decisions 173, 176). When the pot is empty the relic **stops** until more AP arrive. The **pushers** are the units that put AP into the pot since it was last empty, are on the field and stand **inside the capture radius**: the relic moves only while at least 10 of them are inside (decision 225). The **path** is chosen by the player whose unit first tries to move the relic while its pot is empty; later pushes follow it until the pot is empty again (decision 219).
- **RELIC-25** **Crushing kills** (decision 138): a crushed unit dies, whatever its team. A relic crushes only when pushed with **more than the minimum number of pushers**: with 10 + *n* pushers it crushes the **first *n* units** it meets on its path, one by one, and stops at the next one. (Decisions 115, 185)
- **RELIC-26** **Water**: relics cross water only on **reinforced bridges** (decision 99): **20 AP**, **10 min** to build, **400 HP**. If the bridge is destroyed while a relic or an HQ is on it, that relic or HQ is **lost** (decision 116):
  - a lost relic **leaves the battle**; a team still needs **5 relics** for the timer, so with fewer than 5 relics left only the HQ victory remains;
  - a lost HQ **eliminates its team**, as if destroyed (decision 46j).
- **RELIC-27** Relics are **indestructible**.
- **RELIC-28** A relic with no possible path (e.g. walled in) **stays stuck**. Destroying the walls frees it. It can still be captured where it stands.

## 6. Open questions
None. See `specs/95-open-questions.md`.
