# Step 1. Is road safety improving, and on which roads?
# Collision rates per bn vehicle-km, GB, 2015-2024 (DfT table RAS0302)

source("R/setup.R")

# read_ras0302() and road_groups come from setup.R
road_levels <- road_groups$road
road_cols <- setNames(unname(pal[1:5]), road_levels)

collisions <- read_ras0302("Collisions")
rates <- read_ras0302("Collision_rates") |>
  filter(unit == "Per billion vehicle kilometres")

counts_by_road <- collisions |>
  inner_join(road_groups, by = c("road_type", "road_class")) |>
  mutate(road = factor(road, road_levels))
rates_by_road <- rates |>
  inner_join(road_groups, by = c("road_type", "road_class")) |>
  mutate(road = factor(road, road_levels))

# ---- Counts and rates rank the roads differently ---------------------------
compare_2024 <- counts_by_road |>
  filter(year == 2024, severity == "All collisions") |>
  select(road, collisions = value) |>
  left_join(rates_by_road |>
              filter(year == 2024, severity == "All collisions") |>
              select(road, rate_per_bn_vkm = value), by = "road") |>
  mutate(traffic_bn_vkm = collisions / rate_per_bn_vkm,
         rank_by_count = rank(-collisions),
         rank_by_rate = rank(-rate_per_bn_vkm)) |>
  arrange(rank_by_count)
print(compare_2024)
write.csv(compare_2024, file.path(out_dir, "step1_counts_vs_rates_2024.csv"), row.names = FALSE)

for (i in seq_len(nrow(compare_2024))) {
  r <- compare_2024[i, ]
  note(paste0("2024_", r$road), sprintf("collisions %s; rate %.0f per bn vkm; traffic %.1f bn vkm; rank count %d, rank rate %d",
                                        format(r$collisions, big.mark = ","), r$rate_per_bn_vkm,
                                        r$traffic_bn_vkm, r$rank_by_count, r$rank_by_rate))
}

# ---- Ten-year change in rates ----------------------------------------------
change <- rates_by_road |>
  filter(year %in% c(2015, 2024), severity %in% c("All collisions", "FSC (adjusted)")) |>
  select(road, severity, year, value) |>
  pivot_wider(names_from = year, values_from = value, names_prefix = "y") |>
  mutate(change_pct = 100 * (y2024 / y2015 - 1))
print(change)
write.csv(change, file.path(out_dir, "step1_rate_change_2015_2024.csv"), row.names = FALSE)
for (i in seq_len(nrow(change))) {
  r <- change[i, ]
  note(paste0("rate_change_", r$severity, "_", r$road),
       sprintf("%.0f (2015) -> %.0f (2024), %+.0f%%", r$y2015, r$y2024, r$change_pct))
}

# ---- Figure: rates over ten years ------------------------------------------
fig_data <- rates_by_road |>
  filter(severity %in% c("All collisions", "FSC (adjusted)")) |>
  mutate(panel = factor(ifelse(severity == "All collisions", "All injury collisions",
                               "Fatal or serious collisions (adjusted)"),
                        c("All injury collisions", "Fatal or serious collisions (adjusted)")))
write.csv(fig_data |> select(panel, road, year, rate_per_bn_vkm = value),
          file.path(out_dir, "step1_rates_by_road.csv"), row.names = FALSE)

end_labels <- fig_data |> filter(year == 2024)

p1 <- ggplot(fig_data, aes(year, value, colour = road)) +
  geom_line(linewidth = 0.8, lineend = "round", linejoin = "round") +
  geom_point(data = end_labels, size = 2.6, shape = 21, fill = NA, stroke = 0) +
  geom_point(data = end_labels, aes(fill = road), size = 2.4, shape = 21, colour = "white", stroke = 0.6) +
  geom_text(data = end_labels, aes(label = road), colour = ink2, hjust = 0, nudge_x = 0.3,
            size = 3, show.legend = FALSE) +
  facet_wrap(~panel, scales = "free_y") +
  scale_colour_manual(values = road_cols, guide = "none") +
  scale_fill_manual(values = road_cols, guide = "none") +
  scale_x_continuous(breaks = seq(2015, 2024, 3), expand = expansion(mult = c(0.02, 0.45))) +
  scale_y_continuous(limits = c(0, NA), expand = expansion(mult = c(0, 0.05))) +
  labs(title = "Urban roads have about 12 times the collision rate of motorways",
       subtitle = "Reported collisions per billion vehicle-km, Great Britain, 2015-2024",
       x = NULL, y = "Collisions per billion vehicle-km",
       caption = "Source: DfT table RAS0302 (2024 edition). Minor roads are B, C and unclassified roads.") +
  theme_project()
save_fig(p1, "step1_rates_by_road.png", width = 10, height = 5)

# ---- Figure: the reporting change behind "serious" -------------------------
gb_fsc <- collisions |>
  filter(road_type == "All roads", road_class == "Total [note 5]",
         severity %in% c("FSC (unadjusted)", "FSC (adjusted)")) |>
  mutate(series = ifelse(severity == "FSC (adjusted)", "Adjusted (DfT estimate)", "As recorded by police"))
write.csv(gb_fsc |> select(series, year, collisions = value),
          file.path(out_dir, "step1_fsc_recorded_vs_adjusted.csv"), row.names = FALSE)

fsc_wide <- gb_fsc |> select(series, year, value) |> pivot_wider(names_from = series, values_from = value)
print(fsc_wide)
note("gb_fsc_recorded_2015_2024", paste(fsc_wide$`As recorded by police`[fsc_wide$year %in% c(2015, 2024)], collapse = " -> "))
note("gb_fsc_adjusted_2015_2024", paste(round(fsc_wide$`Adjusted (DfT estimate)`[fsc_wide$year %in% c(2015, 2024)]), collapse = " -> "))
note("gb_fsc_gap_2015_pct", round(100 * (fsc_wide$`Adjusted (DfT estimate)`[1] / fsc_wide$`As recorded by police`[1] - 1), 1))
note("gb_fsc_gap_2024_pct", round(100 * (fsc_wide$`Adjusted (DfT estimate)`[10] / fsc_wide$`As recorded by police`[10] - 1), 1))
note("gb_fsc_recorded_change_pct", round(100 * (fsc_wide$`As recorded by police`[10] / fsc_wide$`As recorded by police`[1] - 1), 1))
note("gb_fsc_adjusted_change_pct", round(100 * (fsc_wide$`Adjusted (DfT estimate)`[10] / fsc_wide$`Adjusted (DfT estimate)`[1] - 1), 1))
note("urban_A_vs_motorway_rate_2024", round(compare_2024$rate_per_bn_vkm[compare_2024$road == "Urban A roads"] /
                                              compare_2024$rate_per_bn_vkm[compare_2024$road == "Motorways"], 1))
note("urban_minor_vs_motorway_rate_2024", round(compare_2024$rate_per_bn_vkm[compare_2024$road == "Urban minor roads"] /
                                                  compare_2024$rate_per_bn_vkm[compare_2024$road == "Motorways"], 1))

fsc_cols <- c("As recorded by police" = unname(pal["orange"]), "Adjusted (DfT estimate)" = unname(pal["blue"]))
fsc_end <- gb_fsc |> filter(year == 2024)
p1b <- ggplot(gb_fsc, aes(year, value, colour = series)) +
  geom_line(linewidth = 0.8, lineend = "round") +
  geom_point(data = fsc_end, aes(fill = series), size = 2.4, shape = 21, colour = "white", stroke = 0.6) +
  geom_text(data = fsc_end, aes(label = series), colour = ink2, hjust = 0, nudge_x = 0.25, size = 3.2) +
  scale_colour_manual(values = fsc_cols, guide = "none") +
  scale_fill_manual(values = fsc_cols, guide = "none") +
  scale_x_continuous(breaks = 2015:2024, expand = expansion(mult = c(0.02, 0.32))) +
  scale_y_continuous(labels = label_comma(), limits = c(0, NA), expand = expansion(mult = c(0, 0.05))) +
  labs(title = "Recorded serious collisions rose 16%; on a consistent basis they fell 11%",
       subtitle = "Fatal or serious collisions, Great Britain, 2015-2024",
       x = NULL, y = "Collisions",
       caption = paste("Source: DfT table RAS0302 (2024 edition). From 2016 many police forces moved to injury-based",
                       "reporting systems (such as CRASH),\nwhich record more injuries as serious. DfT's adjusted series estimates every year on the injury-based basis.")) +
  theme_project()
save_fig(p1b, "step1_serious_recorded_vs_adjusted.png", width = 9, height = 5)

write_key("step1")
