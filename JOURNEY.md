# How the thinking developed

This project grew out of the master's course *Computational Methods for Safety and Reliability in Transport*
(autumn 2025), and I rebuilt and extended it in 2026. This file follows the reasoning behind it. Each step starts
with a question, something gets in the way, and that changes the approach and leads to the next question. The code
for each step is in `R/`, and every number below comes from the files in `outputs/`.

| Step | Question | What got in the way | How it changed the approach |
|---|---|---|---|
| [0](#step-0-what-should-be-measured) | What should be measured? | Open data measures only some of the planned indicators | Work with collision rates and the conditions at each collision |
| [1](#step-1-is-road-safety-improving-and-on-which-roads) | Is road safety improving, and on which roads? | Counts ignore traffic, and the way police record "serious" changed | Use rates per vehicle-km and DfT's adjusted severity |
| [2](#step-2-where-are-collisions-more-frequent-than-expected) | Where are collisions more frequent than expected for the traffic? | Authorities differ far more than a Poisson model allows | Move to a Negative Binomial model |
| [3](#step-3-when-a-collision-happens-what-makes-it-serious) | When a collision happens, what makes it serious? | Police forces record injuries differently, and the "unknown" codes measure who reported the collision | Model the adjusted severity, and drop the ordered model as the main one |
| [4](#step-4-back-to-the-map) | What does this say about the map, and what can't it say? | No data on vehicle technology, driver behaviour or how roads wear | State the gaps openly |

---

## Step 0. What should be measured?

The starting point was a Safe System map for urban arterial roads. It links a hazard (speed) and exposure (traffic) to
human, road and vehicle factors, and those to two outcomes: how many crashes and how serious they are.
Each box has an indicator to measure.

![Safe System map](figures/step0_safe_system_map_2025.png)

The next check was which of these indicators the open DfT data can actually give.

| Map box | Indicator in the map | What these data offer |
|---|---|---|
| Hazard | 85th-percentile speed | Only the speed limit where a collision happened |
| Exposure | Vehicle-km per road segment | Vehicle-km per road group nationally (RAS0302) and per local authority (RAS0403), not per segment |
| Human factors | Vulnerable road user share | Casualties by road user type per authority (RAS0403), not their share of traffic |
| Human factors | Pedestrian crossings per day | Only the crossing facility where a collision happened |
| Road environment | Intersection density | Only the junction type where a collision happened |
| Vehicle factors | Automated emergency braking | Nothing |
| Outcomes | Crashes per year | Yes: collision records and the RAS tables |
| Outcomes | Fatal and serious injuries per year | Yes, but with a reporting problem (Step 1) |

Two indicators are in the data as the map defines them. Traffic exists, but only per road group or per authority.
Three exist only as notes on the collision record, which describe the crashes but say nothing about the roads
where nothing happened. One exists only in part, and one not at all. The data also hold things the map left out: lighting, weather, road surface and the number
of vehicles involved.

**What this led to:** the project works with what the data can measure, which is collision rates with real traffic figures
(Steps 1 and 2) and the conditions recorded at each collision (Step 3).

---

## Step 1. Is road safety improving, and on which roads?

Code: `R/step1_national_trends.R`. Data: RAS0302, Great Britain, 2015 to 2024.

**From counts to rates.** Collision counts are the obvious place to start, but they mostly show where the traffic is.
A busy road can have many collisions and still be safe per km driven. RAS0302 also publishes rates per billion
vehicle-km, so the comparison moved from counts to rates.

**Result.** With traffic taken into account, the roads rank differently. Rural A roads had more collisions than
rural minor roads in 2024 (16,019 against 14,955), but per km driven the minor roads were almost twice as risky
(184 against 99 collisions per billion vehicle-km). Urban roads have about 12 times the motorway rate. Rates of all
injury collisions fell between 26% and 44% from 2015 to 2024 on every road group.

![Collision rates by road group](figures/step1_rates_by_road.png)

**Can "serious" be trusted?** Fatal or serious collisions *as recorded* rose 16% from 2015 to 2024 (21,598 to 25,069).
DfT's notes explain why that number can't be trusted: from 2016 many police forces moved to injury-based reporting
systems, which record more injuries as serious. On DfT's adjusted basis, which puts every year on the same footing,
fatal or serious collisions *fell* 11% (30,187 to 26,734). The adjusted series is what the rate figure above uses.

![Recorded and adjusted serious collisions](figures/step1_serious_recorded_vs_adjusted.png)

**What this led to:** national rates say which kinds of road are riskier, but not *where*. Step 2 goes to local
authorities.

---

## Step 2. Where are collisions more frequent than expected?

Code: `R/step2_authority_frequency.R`. Data: 2024 collision records and RAS0403.

**Traffic per authority.** RAS0403 gives each authority's collisions and its collision rate per billion vehicle-km,
so traffic = collisions / rate. As a check, the collision counts from the records match RAS0403 exactly for all
206 authorities. Buckinghamshire drops out because DfT publishes no rate for it, and so does the Heathrow airport
area. That leaves 100,287 of the 100,927 collisions.

**What goes in the model.** The predictors must not come from the collision counts themselves, or the model would be
explaining collisions with collisions. That leaves two: traffic and the type of authority (English unitary, English
county, metropolitan district, London borough, Welsh authority, Scottish council).

**Poisson doesn't fit.** A Poisson model assumes the variance equals the mean. Here the leftover variance is about 85
times what Poisson allows (dispersion statistic 85.3), so the next step was a Negative Binomial model, which allows extra variance.
AIC dropped from 17,349 to 2,624.

**Result.** Collisions grow more slowly than traffic: the traffic elasticity is 0.74 (95% CI 0.65 to 0.83), so
doubling the traffic adds about two thirds more collisions, not twice as many. A model that forces the elasticity to 1
fits worse (AIC 2,651). With the same traffic, London boroughs have 3.2 times the collisions of English unitary
authorities (95% CI 2.6 to 3.9), and Welsh and Scottish authorities have about 0.45 and 0.37 times.

![Collisions against traffic](figures/step2_collisions_vs_traffic.png)

**Empirical Bayes did less than expected.** The Empirical Bayes estimate weights an authority's own count
against the model's prediction, and leans on the model when the count is small and unreliable. Here the weight on
the model has a median of only 0.014, and it passes 0.1 only for five small authorities, four of them islands (the
Isles of Scilly, with 2 collisions, gets 0.67). With hundreds of collisions per authority, the observed counts are
already reliable, so the method mostly trusts them. It would matter much more at the level of single junctions
or road sections.

![Authorities above and below expectation](figures/step2_eb_excess.png)

**A limit these data can't fix.** The top of the list is mostly big cities (Birmingham, Bradford, Leeds,
Nottingham, Liverpool, Westminster) and some large counties. Part of that is the model: "authority type" can't tell
a dense city from a rural district. Glasgow and the Highlands are both "Scottish councils". Population or road length
per authority would help, but they are not in these tables. So the list means "more collisions than traffic and
authority type predict", not "worse managed".

**What this led to:** frequency says where collisions happen, not how bad they are. Step 3 looks at severity.

---

## Step 3. When a collision happens, what makes it serious?

Code: `R/step3_severity.R`. Data: 100,915 collisions from the 2024 records (12 dropped because the speed limit,
area or light code was missing or unallocated).

**Reporting systems.** 59% of these collisions were recorded by police forces using injury-based systems. Those
forces record 28.5% of collisions as fatal or serious, the others 19.7%. Holding the road and weather conditions
fixed, the injury-based systems still have 1.55 times the odds of "serious" (95% CI 1.50 to 1.60). That is a
recording effect, not a road effect. So the main model uses DfT's adjusted severity, the estimated probability that
each collision would count as serious under injury-based reporting. Because that outcome is a probability, the
model is a fractional logit (quasi-binomial). DfT re-estimates this adjustment every year, which is why the data
copy is pinned (see `data/README.md`).

**The "unknown" codes measure the reporting route.** The first fit of this model said an *unknown* road surface lowers
the chance of a serious outcome by 15.7 percentage points. No road can do that. The reason: 94% of the collisions with
unknown surface were reported by the public on a self-completion form, with no police at the scene, and only 7.3% of
them were fatal or serious, against 25.3% for the rest. The unknown and not-recorded categories stay in the model as
controls, but they are not plotted, because they describe how a collision was reported. As a check, the
model was refitted without the 21,519 self-reported collisions: none of the speed, area, light, junction, vehicle and road-class
effects moved by more than 1.9 percentage points.

**Roundabouts were hiding.** The 2024 junction field has no roundabout code, so roundabout collisions were spread
over "not at a junction" and "not recorded". Roundabouts come from the road type field instead (6,204 collisions).

**Result.** The average probability of a fatal or serious outcome is 26.5%. Compared with the reference levels:

- a single-vehicle collision: +10.1 percentage points (two or more vehicles is the reference);
- a 60 mph limit: +8.6 points against 30 mph; 70 mph roads, mostly motorways and dual carriageways, add less (+4.7);
- darkness: +3.8 points with street lights, +2.9 without;
- a rural road: +3.1 points;
- a roundabout: −8.3 points against a collision away from a junction; a motorway: −5.9 points against an A road.

![Average marginal effects](figures/step3_marginal_effects.png)

**The ordered model's assumption fails.** An ordered logit (slight < serious < fatal) assumes each condition shifts
the odds by the same factor at both cuts of the scale. Fitted separately, the two
cuts differ by more than chance for 16 of the 25 conditions. Speed is the clearest case. A 60 mph limit has an odds ratio of
1.52 for "serious or worse" but 2.65 for "fatal", and 70 mph has 1.23 against 2.78. Speed matters far more for
deaths than for serious injuries. So the main results use the serious-or-fatal model, and the ordered model is kept
only as a comparison (`outputs/step3_ordered_assumption_check.csv`).

![Ordered-model check](figures/step3_ordered_check.png)

---

## Step 4. Back to the map

| Map box | What this project found | What it can't say |
|---|---|---|
| Hazard: speed | Higher limits make a serious outcome more likely, and speed matters most for deaths | Actual speeds, only limits |
| Exposure: traffic | Urban roads have about 12 times the motorway rate; collisions grow more slowly than traffic (0.74) | Traffic per road segment |
| Human factors | Single-vehicle collisions are the most likely to be serious (+10.1 points) | Behaviour, pedestrians and cyclists in traffic |
| Road environment | Roundabouts lower severity; darkness and rural roads raise it | Intersection density, road condition |
| Vehicle factors | Nothing | Everything in this box |
| Outcomes | Rates fell by 26% to 44%; fatal or serious collisions fell 11% once reporting is adjusted | Injuries that never reach the police |

**What is still missing.** These data hold no record of how the road itself, its signals, barriers or surface, wears or
fails. So the project can describe safety, but not reliability. The open question it leads to is where condition and
failure data would come from.
