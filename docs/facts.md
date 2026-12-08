# Facts used in the game

Every statement the game makes about sea turtles is listed here with its source, so it can be checked and corrected. Translation keys refer to `i18n/strings.csv`.

| Key | What the game says | Sources |
|---|---|---|
| `INTRO_HINT` | Hatchlings leave the nest once the sand has cooled, usually at night. | B. E. Witherington and R. E. Martin, *Understanding, Assessing, and Resolving Light-Pollution Problems on Sea Turtle Nesting Beaches*, Florida Marine Research Institute Technical Report TR-2 (3rd ed., 2003). |
| `FACT_LIGHTS`, `LIGHT_HINT` | Hatchlings crawl toward the brightest part of the horizon; on a natural beach that is the sea. Lights on land can be brighter, and hatchlings that follow them end up on roads and in car parks, where they die of exhaustion, dehydration or traffic. | Witherington and Martin (2003), as above. Queensland Parks and Wildlife Service, [Cut the Glow](https://apps.des.qld.gov.au/park-brochures/cut-the-glow/2-3). Sunshine Coast Council, [Threats to marine turtles](https://www.sunshinecoast.qld.gov.au/environment/native-animals/marine-turtles/threats-to-marine-turtles). |
| `ACTION_LIGHTS` | During nesting season, switch off or shield lights that shine onto the beach. | Cut the Glow, as above. |
| `FACT_ONE_IN_THOUSAND` | Only about one hatchling in a thousand grows up. | A widely used estimate in conservation education. **To do:** cite a primary source before release; the real figure varies by species and place, so the game says "about". |

## How the game models it

- Each hatchling turns toward the brightest direction it sees: the sky over the sea, plus every lamp and lit window, each fading with the square of its distance (`ShoreLights.sense`). The player's hatchling feels the same pull and has to steer against it.
- The brightness values are not measurements. They were tuned with `tools/sim_clutch.gd` so that, with the lights on, a little under half of the hatchlings following instinct alone reach the sea, and with them off, all of them do. The boardwalk lamps are also bright enough that a player who never steers against the pull is drawn off the beach. Real losses vary widely from beach to beach.
- A real green turtle nest holds about 100 eggs. The game spreads 100 hatchlings over ten nests, with nests opening at different times, so that the beach is not too crowded to read.

Before release, the whole list should be reviewed by a sea turtle conservation organisation.
