# Step 3. When a collision happens, what makes it serious?
# One row per collision, Great Britain, 2024. Outcome: fatal or serious (KSI) vs
# slight, plus an ordered model (slight < serious < fatal)

source("R/setup.R")

d <- read_collisions()

# ---- Build the variables -----------------------------------------------------
# Codes are in DfT's data guide (data/raw/...data-guide-2025.xlsx).
# No roundabout code in the 2024 junction field, so take them from road_type
sev <- d |>
  filter(speed_limit > 0, urban_or_rural_area %in% c(1, 2), light_conditions > 0) |>
  transmute(
    severity3 = factor(c("Fatal", "Serious", "Slight")[collision_severity],
                       levels = c("Slight", "Serious", "Fatal"), ordered = TRUE),
    ksi = as.integer(collision_severity %in% c(1, 2)),
    fatal = as.integer(collision_severity == 1),
    # DfT adjusted severity = prob. of being serious under injury-based reporting.
    # Fatal stays fatal.
    ksi_adj = ifelse(collision_severity == 1, 1, collision_adjusted_severity_serious),
    reporting = factor(ifelse(collision_injury_based == 1, "Injury-based", "Severity-based"),
                       levels = c("Severity-based", "Injury-based")),
    # self-completion form filled in by the public, no police at the scene
    self_reported = did_police_officer_attend_scene_of_accident == 3,
    speed = relevel(factor(paste(speed_limit, "mph"), levels = paste(c(20, 30, 40, 50, 60, 70), "mph")), ref = "30 mph"),
    area = factor(ifelse(urban_or_rural_area == 1, "Urban", "Rural"), levels = c("Urban", "Rural")),
    light = factor(case_when(light_conditions == 1 ~ "Daylight",
                             light_conditions == 4 ~ "Dark, lit",
                             light_conditions %in% c(5, 6) ~ "Dark, unlit or no lighting",
                             TRUE ~ "Dark, lighting unknown"),
                   levels = c("Daylight", "Dark, lit", "Dark, unlit or no lighting", "Dark, lighting unknown")),
    weather = factor(case_when(weather_conditions == 1 ~ "Fine",
                               weather_conditions == 2 ~ "Rain",
                               weather_conditions %in% c(3, 6) ~ "Snow",
                               weather_conditions %in% c(4, 5) ~ "High winds",
                               weather_conditions == 7 ~ "Fog or mist",
                               TRUE ~ "Other or unknown"),
                     levels = c("Fine", "Rain", "Snow", "High winds", "Fog or mist", "Other or unknown")),
    surface = factor(case_when(road_surface_conditions == 1 ~ "Dry",
                               road_surface_conditions == 2 ~ "Wet or damp",
                               road_surface_conditions %in% c(3, 4) ~ "Snow, frost or ice",
                               road_surface_conditions == 5 ~ "Flood",
                               TRUE ~ "Unknown"),
                     levels = c("Dry", "Wet or damp", "Snow, frost or ice", "Flood", "Unknown")),
    junction = factor(case_when(road_type == 1 ~ "Roundabout",
                                junction_detail == 0 ~ "Not at a junction",
                                junction_detail == 13 ~ "T or staggered junction",
                                junction_detail == 16 ~ "Crossroads",
                                junction_detail == 17 ~ "More than four arms",
                                junction_detail == 18 ~ "Private drive or entrance",
                                junction_detail == 19 ~ "Other junction",
                                TRUE ~ "Not recorded"),
                      levels = c("Not at a junction", "Roundabout", "T or staggered junction", "Crossroads",
                                 "More than four arms", "Private drive or entrance", "Other junction", "Not recorded")),
    vehicles = factor(ifelse(number_of_vehicles == 1, "Single vehicle", "Two or more"),
                      levels = c("Two or more", "Single vehicle")),
    road_class = factor(case_when(first_road_class %in% c(1, 2) ~ "Motorway",
                                  first_road_class == 3 ~ "A road",
                                  first_road_class == 4 ~ "B road",
                                  TRUE ~ "C or unclassified"),
                        levels = c("A road", "Motorway", "B road", "C or unclassified"))
  )

note("collisions_used", nrow(sev))
note("collisions_dropped", nrow(d) - nrow(sev))
note("ksi_share_recorded_pct", round(100 * mean(sev$ksi), 1))
note("ksi_share_adjusted_pct", round(100 * mean(sev$ksi_adj), 1))
note("fatal_share_pct", round(100 * mean(sev$fatal), 2))
note("injury_based_share_pct", round(100 * mean(sev$reporting == "Injury-based"), 1))
note("ksi_share_by_reporting_pct", paste(sprintf("%s %.1f", levels(sev$reporting),
                                                 100 * tapply(sev$ksi, sev$reporting, mean)), collapse = "; "))
note("self_reported_share_pct", round(100 * mean(sev$self_reported), 1))
note("ksi_share_self_reported_pct", round(100 * mean(sev$ksi[sev$self_reported]), 1))
note("unknown_surface_self_reported_pct", sprintf("%.1f of %d collisions with unknown surface; KSI %.1f%% (known surface: %.1f%%)",
                                                  100 * mean(sev$self_reported[sev$surface == "Unknown"]),
                                                  sum(sev$surface == "Unknown"),
                                                  100 * mean(sev$ksi[sev$surface == "Unknown"]),
                                                  100 * mean(sev$ksi[sev$surface != "Unknown"])))

# Levels that mean "missing", not a road condition. Kept as controls but not
# plotted: most are self-reported collisions, which are rarely serious, so the
# effects are really about how the collision was reported.
unknown_levels <- c("Dark, lighting unknown", "Other or unknown", "Unknown", "Not recorded")

predictors <- c("speed", "area", "light", "weather", "surface", "junction", "vehicles", "road_class")
rhs <- paste(predictors, collapse = " + ")

# ---- First try: recorded severity -------------------------------------------
# reporting system added as a variable to see how big its effect is
m_raw <- glm(as.formula(paste("ksi ~", rhs, "+ reporting")), family = binomial, data = sev)
b_rep <- coef(summary(m_raw))["reportingInjury-based", ]
note("or_injury_based_reporting", sprintf("%.2f (95%% CI %.2f to %.2f)", exp(b_rep[1]),
                                          exp(b_rep[1] - 1.96 * b_rep[2]), exp(b_rep[1] + 1.96 * b_rep[2])))

# ---- Main model: DfT's adjusted severity ------------------------------------
# Fractional logit: outcome is a probability (0 to 1), hence quasi-binomial
m_adj <- glm(as.formula(paste("ksi_adj ~", rhs)), family = quasibinomial, data = sev)

# Average marginal effects w/ delta-method SEs: switch every collision from the
# reference level to this level and average the change in the probability of KSI.
ame_for <- function(model, data, var) {
  b <- coef(model); V <- vcov(model)
  tt <- delete.response(terms(model))
  lv <- levels(data[[var]])
  X_at <- function(level) {
    nd <- data
    nd[[var]] <- factor(level, levels = lv)
    model.matrix(tt, model.frame(tt, nd, xlev = model$xlevels), contrasts.arg = model$contrasts)
  }
  X0 <- X_at(lv[1]); eta0 <- drop(X0 %*% b)
  bind_rows(lapply(lv[-1], function(L) {
    X1 <- X_at(L); eta1 <- drop(X1 %*% b)
    g <- colMeans(dlogis(eta1) * X1) - colMeans(dlogis(eta0) * X0)
    data.frame(variable = var, level = L, reference = lv[1],
               ame = mean(plogis(eta1) - plogis(eta0)),
               se = sqrt(drop(t(g) %*% V %*% g)))
  }))
}
ames <- bind_rows(lapply(predictors, function(v) ame_for(m_adj, sev, v))) |>
  mutate(ame_pp = 100 * ame, lo_pp = 100 * (ame - 1.96 * se), hi_pp = 100 * (ame + 1.96 * se))
print(ames |> select(variable, level, ame_pp, lo_pp, hi_pp), digits = 2)
write.csv(ames, file.path(out_dir, "step3_average_marginal_effects.csv"), row.names = FALSE)
for (i in seq_len(nrow(ames))) {
  note(paste0("ame_", ames$variable[i], "_", ames$level[i]),
       sprintf("%+.1f pp (%+.1f to %+.1f)", ames$ame_pp[i], ames$lo_pp[i], ames$hi_pp[i]))
}

# ---- Check: the same model without self-reported collisions -----------------
police <- sev |> filter(!self_reported)
m_adj_police <- glm(as.formula(paste("ksi_adj ~", rhs)), family = quasibinomial, data = police)
check_vars <- c("speed", "area", "light", "vehicles", "junction", "road_class")
ames_police <- bind_rows(lapply(check_vars, function(v) ame_for(m_adj_police, police, v))) |>
  mutate(ame_pp_police = 100 * ame) |>
  select(variable, level, ame_pp_police)
robust <- ames |> select(variable, level, ame_pp) |> inner_join(ames_police, by = c("variable", "level")) |>
  filter(!level %in% unknown_levels)
print(robust, digits = 2)
write.csv(robust, file.path(out_dir, "step3_check_without_self_reported.csv"), row.names = FALSE)
note("check_police_reported_n", nrow(police))
note("check_police_reported_max_abs_change_pp", round(max(abs(robust$ame_pp_police - robust$ame_pp)), 1))
note("check_police_reported_examples", paste(sprintf("%s %s: %+.1f -> %+.1f", robust$variable, robust$level,
                                                     robust$ame_pp, robust$ame_pp_police)[robust$level %in%
                                                     c("60 mph", "Rural", "Dark, lit", "Single vehicle", "Roundabout")], collapse = " | "))

# ---- Ordered model and a check of its main assumption -----------------------
# Ordered logit assumes each predictor shifts the odds by the same factor at both
# cuts (serious or worse, fatal). Rough check, like a Brant test: fit the 2 cuts as
# separate logits and compare.
m_ord <- MASS::polr(as.formula(paste("severity3 ~", rhs, "+ reporting")), data = sev, Hess = TRUE)
m_fatal <- glm(as.formula(paste("fatal ~", rhs, "+ reporting")), family = binomial, data = sev)

cut1 <- coef(summary(m_raw)); cut2 <- coef(summary(m_fatal))
terms_po <- setdiff(intersect(rownames(cut1), rownames(cut2)), "(Intercept)")
po <- data.frame(term = terms_po,
                 or_ksi = exp(cut1[terms_po, 1]), or_fatal = exp(cut2[terms_po, 1]),
                 or_ordered = exp(coef(m_ord)[terms_po]),
                 z_diff = (cut2[terms_po, 1] - cut1[terms_po, 1]) / sqrt(cut1[terms_po, 2]^2 + cut2[terms_po, 2]^2))
write.csv(po, file.path(out_dir, "step3_ordered_assumption_check.csv"), row.names = FALSE)
po$shown <- !(sub("^(speed|area|light|weather|surface|junction|vehicles|road_class|reporting)", "", po$term) %in% unknown_levels) &
  !startsWith(po$term, "reporting")
note("po_terms_checked", nrow(po))
note("po_terms_differ_z_gt_1.96", sum(abs(po$z_diff) > 1.96))
note("po_shown_terms", sum(po$shown))
note("po_shown_terms_differ", sum(abs(po$z_diff[po$shown]) > 1.96))
big <- po |> arrange(desc(abs(z_diff))) |> head(5)
note("po_largest_differences", paste(sprintf("%s: OR %.2f (serious or worse) vs %.2f (fatal)",
                                             big$term, big$or_ksi, big$or_fatal), collapse = " | "))

# ---- Figure: average marginal effects ---------------------------------------
var_labels <- c(speed = "Speed limit (vs 30 mph)", area = "Area (vs urban)", light = "Light (vs daylight)",
                weather = "Weather (vs fine)", surface = "Road surface (vs dry)",
                junction = "Junction (vs not at a junction)", vehicles = "Vehicles (vs two or more)",
                road_class = "Road class (vs A road)")
fig3 <- ames |>
  filter(!level %in% unknown_levels) |>
  mutate(variable = factor(var_labels[variable], var_labels),
         level = factor(level, rev(unique(level))))
p3 <- ggplot(fig3, aes(ame_pp, level)) +
  geom_vline(xintercept = 0, colour = ink2, linewidth = 0.4, linetype = "dashed") +
  geom_linerange(aes(xmin = lo_pp, xmax = hi_pp), colour = pal["blue"], linewidth = 0.8) +
  geom_point(shape = 21, fill = pal["blue"], colour = "white", stroke = 0.5, size = 2.6) +
  facet_grid(variable ~ ., scales = "free_y", space = "free_y", switch = "y") +
  labs(title = "Single-vehicle crashes, 60 mph limits, darkness and rural roads make a serious outcome more likely",
       subtitle = sprintf("Change in the probability that a collision is fatal or serious, percentage points (95%% CI). Average: %.1f%%.",
                          100 * mean(sev$ksi_adj)),
       x = "Percentage points", y = NULL,
       caption = paste0("Fractional logit on DfT's adjusted severity, ", format(nrow(sev), big.mark = ","),
                        " collisions in Great Britain, 2024. Each effect holds the other conditions as recorded.\n",
                        "Unknown or not-recorded categories are in the model but not shown: most are collisions the public ",
                        "reported online, which are rarely serious.")) +
  theme_project() +
  theme(strip.placement = "outside", strip.text.y.left = element_text(angle = 0, hjust = 1, face = "bold", size = 8.5),
        panel.grid.major.y = element_blank(), panel.spacing.y = unit(4, "pt"))
save_fig(p3, "step3_marginal_effects.png", width = 10, height = 9)

# ---- Figure: the ordered-model check ----------------------------------------
po_fig <- po |>
  filter(shown) |>
  mutate(term = sub("^(speed|area|light|weather|surface|junction|vehicles|road_class|reporting)", "", term)) |>
  select(term, `Fatal or serious vs slight` = or_ksi, `Fatal vs the rest` = or_fatal) |>
  pivot_longer(-term, names_to = "cut", values_to = "or") |>
  mutate(term = factor(term, rev(unique(term))))
cut_cols <- c("Fatal or serious vs slight" = unname(pal["blue"]), "Fatal vs the rest" = unname(pal["orange"]))
p3b <- ggplot(po_fig, aes(or, term, fill = cut)) +
  geom_vline(xintercept = 1, colour = ink2, linewidth = 0.4, linetype = "dashed") +
  geom_point(shape = 21, colour = "white", stroke = 0.5, size = 2.6) +
  scale_x_log10() +
  scale_fill_manual(values = cut_cols) +
  labs(title = "Speed limits matter far more for deaths than for serious injuries",
       subtitle = sprintf(paste("Odds ratios at the two cuts of the severity scale. An ordered logit assumes the two dots sit together;",
                                "\nfor %d of the %d conditions shown they differ by more than chance (|z| > 1.96)."),
                          sum(abs(po$z_diff[po$shown]) > 1.96), sum(po$shown)),
       x = "Odds ratio (log scale)", y = NULL,
       caption = "Separate logits on recorded severity, with the reporting system as a control. Table: outputs/step3_ordered_assumption_check.csv") +
  theme_project() +
  theme(panel.grid.major.y = element_line(colour = grid_col, linewidth = 0.2))
save_fig(p3b, "step3_ordered_check.png", width = 9, height = 8)

write_key("step3")
