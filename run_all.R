# Runs everything in order, approx. 5 min on a laptop (mostly the severity models
# in Step 3). Figures go to figures/, tables and key numbers to outputs/
# Open gb-road-collision-models.Rproj first (or setwd() to this folder).

steps <- c("R/step1_national_trends.R",
           "R/step2_authority_frequency.R",
           "R/step3_severity.R")

for (s in steps) {
  message("\n==== ", s)
  source(s, local = new.env())
}
message("\nDone. See figures/ and outputs/.")
