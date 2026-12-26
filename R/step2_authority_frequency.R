# Step 2. Where are collisions more frequent than expected for the traffic?
# One row per local highway authority, 2024. Collisions are from the records.
# RAS0403 has no traffic column but gives collisions and the rate per bn vehicle-km, so
#   traffic (bn vehicle-km) = collisions / rate

source("R/setup.R")

# ---- Traffic per authority from RAS0403 ------------------------------------
# "Collisions" sheet has two tables side by side: numbers (cols 1-15) and
# rates (columns 17-32), blank column in between
x <- read_excel(ras0403_file, sheet = "Collisions", skip = 6, .name_repair = "unique_quiet")
yrs <- paste0("y", 2015:2024)
numbers <- x[, 1:15]
rates <- x[, 17:32]
names(numbers) <- c("region_code", "region", "la_code", "la_name", "severity", yrs)
names(rates) <- c("region_code", "region", "la_code", "la_name", "severity", "unit", yrs)

ras_n <- numbers |>
  filter(severity == "All collisions", !is.na(la_code)) |>
  transmute(la_code, la_name, region, n_ras = suppressWarnings(as.numeric(y2024)))
ras_rate <- rates |>
  filter(severity == "All collisions", unit == "Rate per billion motor vehicle kilometres", !is.na(la_code)) |>
  transmute(la_code, rate_bn_vkm = suppressWarnings(as.numeric(y2024)))
stopifnot(!anyDuplicated(ras_n$la_code), !anyDuplicated(ras_rate$la_code))

# ---- Collisions per authority from the records -----------------------------
d <- read_collisions()
n_records <- d |> count(la_code = local_authority_highway, name = "collisions")
note("records_total", nrow(d))
note("authorities_in_records", nrow(n_records))

type_levels <- c("English unitary", "English county", "Metropolitan district",
                 "London borough", "Welsh authority", "Scottish council")
auth <- n_records |>
  inner_join(ras_n, by = "la_code") |>
  inner_join(ras_rate, by = "la_code") |>
  filter(la_code != "EHEATHROW", !is.na(n_ras), !is.na(rate_bn_vkm), rate_bn_vkm > 0) |>
  mutate(traffic_bn_vkm = n_ras / rate_bn_vkm,
         type = case_when(startsWith(la_code, "E06") ~ "English unitary",
                          startsWith(la_code, "E10") ~ "English county",
                          startsWith(la_code, "E08") ~ "Metropolitan district",
                          startsWith(la_code, "E09") ~ "London borough",
                          startsWith(la_code, "W06") ~ "Welsh authority",
                          startsWith(la_code, "S12") ~ "Scottish council"),
         type = factor(type, type_levels))
stopifnot(!anyNA(auth$type))

dropped <- setdiff(n_records$la_code, auth$la_code)
note("authorities_modelled", nrow(auth))
note("authorities_dropped", paste(dropped, collapse = ", "))
note("collisions_modelled", sum(auth$collisions))
note("counts_match_ras0403", sprintf("%d of %d authorities identical; largest difference %d",
                                     sum(auth$collisions == auth$n_ras), nrow(auth),
                                     max(abs(auth$collisions - auth$n_ras))))
note("authorities_by_type", paste(names(table(auth$type)), table(auth$type), collapse = ", "))
print(table(auth$type))

# ---- Poisson first, then Negative Binomial ---------------------------------
# log(traffic) as a predictor, not an offset, so the data decide how fast
# collisions grow with traffic (usual SPF form)
m_pois <- glm(collisions ~ log(traffic_bn_vkm) + type, family = poisson, data = auth)
dispersion <- sum(residuals(m_pois, type = "pearson")^2) / m_pois$df.residual
note("poisson_dispersion", round(dispersion, 1))

m_nb <- MASS::glm.nb(collisions ~ log(traffic_bn_vkm) + type, data = auth)
m_nb_offset <- MASS::glm.nb(collisions ~ type + offset(log(traffic_bn_vkm)), data = auth)
note("nb_theta", round(m_nb$theta, 2))
note("aic_poisson", round(AIC(m_pois)))
note("aic_nb", round(AIC(m_nb)))
note("aic_nb_fixed_elasticity_1", round(AIC(m_nb_offset)))

est <- coef(summary(m_nb))
wald <- function(term) {
  b <- est[term, "Estimate"]; se <- est[term, "Std. Error"]
  c(est = b, lo = b - 1.96 * se, hi = b + 1.96 * se)
}
el <- wald("log(traffic_bn_vkm)")
note("traffic_elasticity", sprintf("%.2f (95%% CI %.2f to %.2f)", el["est"], el["lo"], el["hi"]))

irr <- data.frame(term = rownames(est)[startsWith(rownames(est), "type")]) |>
  mutate(type = sub("^type", "", term),
         irr = exp(est[term, "Estimate"]),
         lo = exp(est[term, "Estimate"] - 1.96 * est[term, "Std. Error"]),
         hi = exp(est[term, "Estimate"] + 1.96 * est[term, "Std. Error"]))
print(irr)
write.csv(irr, file.path(out_dir, "step2_rate_ratios_by_type.csv"), row.names = FALSE)
for (i in seq_len(nrow(irr))) {
  note(paste0("irr_", irr$type[i]), sprintf("%.2f (%.2f to %.2f)", irr$irr[i], irr$lo[i], irr$hi[i]))
}

# ---- Empirical Bayes: blend each authority's own count with the model ------
# NB variance = mu + mu^2 / theta, so k = 1 / theta and the weight on the model
# is w = 1 / (1 + k * mu). Hauer's method, same as in the Highway Safety Manual.
k <- 1 / m_nb$theta
auth <- auth |>
  mutate(expected = fitted(m_nb),
         w = 1 / (1 + k * expected),
         eb = w * expected + (1 - w) * collisions,
         excess = eb - expected,
         eb_ratio = eb / expected) |>
  arrange(desc(excess))
note("eb_weight_range", sprintf("min %.3f, median %.3f, max %.3f", min(auth$w), median(auth$w), max(auth$w)))
note("eb_weight_above_0.1", paste(sprintf("%s (%d collisions, w %.2f)", auth$la_name[auth$w > 0.1],
                                          auth$collisions[auth$w > 0.1], auth$w[auth$w > 0.1]), collapse = " | "))
note("buckinghamshire", "no 2024 rate published in RAS0403 ([x]), so no traffic figure; its 607 collisions are left out")

write.csv(auth |> select(la_code, la_name, region, type, collisions, traffic_bn_vkm, expected, w, eb, excess, eb_ratio),
          file.path(out_dir, "step2_authorities_eb.csv"), row.names = FALSE)

top <- head(auth, 5)
note("top5_excess", paste(sprintf("%s (%s): %d recorded, %.0f expected, EB %.0f", top$la_name, top$type,
                                  top$collisions, top$expected, top$eb), collapse = " | "))
bottom <- tail(auth, 5)
note("bottom5_excess", paste(sprintf("%s (%s): %d recorded, %.0f expected", bottom$la_name, bottom$type,
                                     bottom$collisions, bottom$expected), collapse = " | "))
top_ratio <- auth |> arrange(desc(eb_ratio)) |> head(5)
note("top5_ratio", paste(sprintf("%s: %.2f", top_ratio$la_name, top_ratio$eb_ratio), collapse = " | "))

# ---- Figure: the safety performance function, one panel per type -----------
grid <- auth |>
  group_by(type) |>
  summarise(lo = min(traffic_bn_vkm), hi = max(traffic_bn_vkm), .groups = "drop") |>
  rowwise() |>
  reframe(type, traffic_bn_vkm = exp(seq(log(lo), log(hi), length.out = 50)))
grid$fit <- predict(m_nb, newdata = grid, type = "response")

context <- auth |> select(traffic_bn_vkm, collisions)
p2 <- ggplot(auth, aes(traffic_bn_vkm, collisions)) +
  geom_point(data = context, colour = context_col, size = 1.6) +
  geom_point(shape = 21, fill = pal["blue"], colour = "white", stroke = 0.5, size = 2.6) +
  geom_line(data = grid, aes(y = fit), colour = ink, linewidth = 0.7) +
  facet_wrap(~type, ncol = 3) +
  scale_x_log10(breaks = c(0.01, 0.1, 1, 10), labels = c("0.01", "0.1", "1", "10")) +
  scale_y_log10(labels = label_comma()) +
  labs(title = "Collisions grow with traffic, and London boroughs sit well above the rest",
       subtitle = "Each dot is one local authority in 2024 (grey: all authorities). Line: Negative Binomial model.",
       x = "Motor traffic, billion vehicle-km (log scale)", y = "Reported collisions (log scale)",
       caption = "Sources: DfT collision records 2024; traffic derived from DfT table RAS0403 (collisions / collision rate).") +
  theme_project()
save_fig(p2, "step2_collisions_vs_traffic.png", width = 10, height = 6.5)

# ---- Figure: authorities furthest above and below expectation ---------------
ends <- bind_rows(head(auth, 10), tail(auth, 10)) |>
  mutate(direction = factor(ifelse(excess > 0, "More than expected", "Fewer than expected"),
                            c("More than expected", "Fewer than expected")),
         la_name = factor(la_name, rev(la_name)))
dir_cols <- c("More than expected" = unname(pal["red"]), "Fewer than expected" = unname(pal["blue"]))
p2b <- ggplot(ends, aes(excess, la_name, fill = direction)) +
  geom_col(width = 0.6) +
  geom_vline(xintercept = 0, colour = axis_col, linewidth = 0.4) +
  geom_text(aes(label = sprintf("%+.0f", excess), hjust = ifelse(excess > 0, -0.15, 1.15)),
            colour = ink2, size = 3) +
  scale_fill_manual(values = dir_cols) +
  scale_x_continuous(expand = expansion(mult = 0.18)) +
  labs(title = "Where collisions differ most from what traffic and authority type predict",
       subtitle = "Empirical Bayes estimate minus model prediction, collisions in 2024 (10 highest and 10 lowest)",
       x = "Collisions above (+) or below (-) expectation", y = NULL,
       caption = "Expectation: Negative Binomial model with traffic and authority type. EB weights the authority's own count against the model.") +
  theme_project() +
  theme(panel.grid.major.y = element_blank())
save_fig(p2b, "step2_eb_excess.png", width = 9, height = 6.5)

write_key("step2")
