# Data

All data come from the UK Department for Transport (DfT). They are published under the
[Open Government Licence v3.0](https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/),
which allows copying them here with this attribution:
*Contains public sector information licensed under the Open Government Licence v3.0.*

| File in `raw/` | What it is | Used in |
|---|---|---|
| `ras0302.xlsx` | Table RAS0302: reported collisions and casualties, numbers and rates per vehicle-km, by severity, road type (urban, rural) and road class, Great Britain, 2015 to 2024 | Step 1 |
| `ras0403.xlsx` | Table RAS0403: reported collisions and casualties, numbers and rates per vehicle-km, by local authority, Great Britain, 2015 to 2024 | Step 2 (traffic per authority) |
| `dft-road-casualty-statistics-collision-2024.csv.gz` | One row per reported injury collision in Great Britain in 2024 (100,927 rows, 44 columns), gzipped | Steps 2 and 3 |
| `dft-road-casualty-statistics-road-safety-open-dataset-data-guide-2025.xlsx` | DfT's code list for the collision file (what each number in each column means) | Step 3 |

## Versions

**The two RAS tables are the 2024 edition**, published on 25 September 2025 with the annual report
*Reported road casualties Great Britain 2024*. DfT published the next edition (data up to 2025) in
September 2026, and the [tables page](https://www.gov.uk/government/statistical-data-sets/reported-road-accidents-vehicles-and-casualties-tables-for-great-britain)
now serves that one. The 2024 edition is kept here so the results can be reproduced.

**The collision file is the version downloaded in November 2025** from DfT's
[road safety open data page](https://www.gov.uk/government/statistical-data-sets/road-safety-open-data)
([direct link](https://data.dft.gov.uk/road-accidents-safety-data/dft-road-casualty-statistics-collision-2024.csv)).
DfT has since re-issued the 2024 file. The re-issued file has the same 100,927 collisions and the same
columns, but two columns changed:

- `collision_adjusted_severity_serious` and `collision_adjusted_severity_slight` differ for 18,047 collisions,
  because DfT re-estimates its severity adjustment every year;
- `local_authority_highway_current` differs for 1,168 collisions, because it follows the latest council boundaries.

Step 3 uses the adjusted severity, so a fresh download would give slightly different numbers. That is why
the November 2025 copy is stored here (gzipped, 4.5 MB). Step 2 uses `local_authority_highway`, which did not change.

## Notes from DfT that matter here

- **Severity reporting changed from 2016.** Many police forces moved to injury-based reporting systems, which record
  more injuries as serious. Serious-injury figures from different forces and years are therefore not directly comparable.
  DfT publishes adjusted figures that estimate every collision on the injury-based basis
  ([guide to severity adjustments](https://www.gov.uk/government/publications/guide-to-severity-adjustments-for-reported-road-casualty-statistics)).
- **Traffic in RAS0403 is motor traffic only** (no pedal cycles). The table gives no rate for Buckinghamshire in 2024,
  so Buckinghamshire has no traffic figure and is left out of Step 2.
- **Only police-reported injury collisions are included.** Collisions with no injury, and many minor injuries,
  never reach these data.
