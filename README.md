# Where do road collisions happen more than expected, and what makes them serious?

A statistical look at reported road collisions in Great Britain, built on open data from the Department for
Transport. It goes from national collision rates (2015 to 2024), to a crash frequency model for 206 local authorities,
to a severity model for 100,915 collisions in 2024.

The project grew out of coursework for the master's course *Computational Methods for Safety and Reliability in
Transport* (autumn 2025). I rebuilt and extended it in 2026. **[JOURNEY.md](JOURNEY.md) follows the reasoning step by
step: what got in the way and how it changed the approach.**

![Collision rates by road group](figures/step1_rates_by_road.png)

## Key results

**1. Urban roads have about 12 times the collision rate of motorways.** In 2024 urban A roads had 360 reported
collisions per billion vehicle-km and motorways 29. Counts alone mislead: rural A roads had more collisions than rural
minor roads, but per km driven the minor roads were almost twice as risky (184 against 99). Rates of all injury
collisions fell between 2015 and 2024 on every road group, by 26% to 44%.

**2. Recorded "serious" collisions rose, but on a consistent basis they fell.** Fatal or serious collisions as
recorded by police rose 16% from 2015 to 2024. Many police forces changed how they record injuries from 2016, and on
DfT's adjusted basis the same collisions fell 11%.

**3. Collisions grow more slowly than traffic.** In a Negative Binomial model for 206 local authorities, the traffic
elasticity is 0.74 (95% CI 0.65 to 0.83): doubling traffic adds about two thirds more collisions. With the same
traffic, London boroughs have 3.2 times the collisions of English unitary authorities.

**4. Single-vehicle crashes, high speed limits, darkness and rural roads make a serious outcome more likely.**
On average 26.5% of collisions are fatal or serious. A single-vehicle crash adds 10.1 percentage points, a 60 mph limit
8.6 (against 30 mph), darkness about 3 to 4, a rural road 3.1. Roundabouts take 8.3 points off.

**5. Speed matters far more for deaths than for serious injuries.** A 60 mph limit has an odds ratio of 1.52 for
"serious or worse" and 2.65 for "fatal". Gaps like this break the main assumption of the usual ordered model, so the
results come from a serious-or-fatal model instead.

![Average marginal effects on a serious outcome](figures/step3_marginal_effects.png)

## The steps

| Step | Question | Method | Script |
|---|---|---|---|
| 0 | What should be measured? | Safe System map, checked against what the data hold | (see JOURNEY.md) |
| 1 | Is road safety improving, and on which roads? | Published rates per billion vehicle-km, adjusted severity | `R/step1_national_trends.R` |
| 2 | Where are collisions more frequent than expected? | Poisson, then Negative Binomial with traffic; Empirical Bayes | `R/step2_authority_frequency.R` |
| 3 | What makes a collision serious? | Fractional logit on adjusted severity, average marginal effects, ordered-logit check | `R/step3_severity.R` |
| 4 | What does this say about the map, and what can't it say? | Summary of what was found and what is missing | (see JOURNEY.md) |

## Files

| File | What it does |
|---|---|
| `run_all.R` | Runs every step in order (about 5 minutes) |
| `R/setup.R` | Packages, file paths, chart style, shared helpers |
| `R/step1_...R` to `R/step3_...R` | One script per step, as in the table above |
| `data/raw/` | DfT tables RAS0302 and RAS0403 (2024 edition), the 2024 collision records, DfT's code guide |
| `figures/` | All charts |
| `outputs/` | Tables behind every chart, and `*_key_numbers.csv` with every number quoted in this README and JOURNEY.md |

## Data

All data are from the Department for Transport and published under the Open Government Licence v3.0. The repository
keeps the exact versions used, because DfT has since published a newer edition of the tables and re-issued the 2024
collision file with revised severity adjustments. Details, sources and links: [data/README.md](data/README.md).

## Run it

1. Install R (4.2 or newer). RStudio is optional.
2. Open `gb-road-collision-models.Rproj`, or set the working directory to this folder.
3. Run `source("run_all.R")`.

The packages `readxl`, `dplyr`, `tidyr`, `ggplot2` and `scales` are installed automatically if they are missing.
`MASS` comes with R.

## Limitations

- **One year of collision records.** The authority and severity models use 2024 only.
- **Police-reported injury collisions only.** Damage-only collisions and many minor injuries never reach the data.
- **Traffic per authority is derived** from DfT's published rates, so it is only as good as DfT's traffic estimates.
  Buckinghamshire has no published rate and is left out.
- **Authority type is a rough stand-in for how urban a place is.** Glasgow and the Highlands are both "Scottish
  councils". Population or road length per authority would help but are not in these tables.
- **Adjusted severity is an estimate.** DfT re-estimates it every year.
- **The severity results are associations.** Conditions are as recorded at the scene, and they say what goes with a
  serious outcome, not what causes it.

## Next steps

- Ten-year panel of authorities (2015 to 2024): analysis done, to be added as Step 5.
- Add population or road length per authority.
- Move to junctions or road sections, where Empirical Bayes matters most because counts are small.

## Credits

Data: Department for Transport, *Reported road casualties Great Britain* and road safety open data.
Contains public sector information licensed under the Open Government Licence v3.0.
Models: R packages `MASS` (Negative Binomial, ordered logit) and base R `glm`.

Code license: MIT (see `LICENSE`). Author: Zia Uddin.
