# setup.R: packages, paths, chart style + small helpers.
# Every step script sources this first. Run from the project folder
# (open gb-road-collision-models.Rproj, or setwd() to it)

pkgs <- c("readxl", "dplyr", "tidyr", "ggplot2", "scales")
missing_pkgs <- pkgs[!pkgs %in% rownames(installed.packages())]
if (length(missing_pkgs)) install.packages(missing_pkgs, repos = "https://cloud.r-project.org")

suppressPackageStartupMessages({
  library(readxl)
  library(dplyr)
  library(tidyr)
  library(ggplot2)
  library(scales)
})
# MASS comes with R. Always call it as MASS::glm.nb() etc., loading it would
# hide dplyr::select()

raw_dir <- "data/raw"
fig_dir <- "figures"
out_dir <- "outputs"
for (d in c(fig_dir, out_dir)) dir.create(d, showWarnings = FALSE)

ras0302_file <- file.path(raw_dir, "ras0302.xlsx")
ras0403_file <- file.path(raw_dir, "ras0403.xlsx")
# 2024 collision records, DfT version from Sept 2025 (gzipped).
# DfT re-issued it in 2026 w/ revised severity adjustments, so keep this copy.
# See data/README.md
collision_file <- file.path(raw_dir, "dft-road-casualty-statistics-collision-2024.csv.gz")

read_collisions <- function() {
  d <- read.csv(collision_file, stringsAsFactors = FALSE)
  stopifnot(nrow(d) == 100927, ncol(d) == 44)
  d
}

# RAS0302 sheets: "Collisions", "Collision_rates", "Casualties", "Casualty_rates".
# header is on row 6, years run across the columns
read_ras0302 <- function(sheet) {
  x <- read_excel(ras0302_file, sheet = sheet, skip = 5)
  names(x)[1:3] <- c("road_type", "road_class", "severity")
  names(x)[names(x) == "Rate unit"] <- "unit"
  x |>
    pivot_longer(matches("^20[0-9]{2}$"), names_to = "year", values_to = "value") |>
    mutate(year = as.integer(year), value = as.numeric(value))
}

# 5 road groups, no overlap. "Other roads" = B, C and unclassified,
# urban and rural exclude motorways (RAS0302 notes 2 and 4)
road_groups <- tribble(
  ~road_type,             ~road_class,   ~road,
  "All roads",            "Motorways",   "Motorways",
  "Roads in urban areas", "A roads",     "Urban A roads",
  "Roads in urban areas", "Other roads", "Urban minor roads",
  "Roads in rural areas", "A roads",     "Rural A roads",
  "Roads in rural areas", "Other roads", "Rural minor roads"
)

# ---- Chart style -----------------------------------------------------------
# colour-blind-checked palette, always in this order. Text stays grey or black.
pal <- c(blue = "#257de0", orange = "#f47230", aqua = "#00b894", yellow = "#f2a600",
         magenta = "#ee7fac", green = "#008a17", violet = "#6a4ce2", red = "#ec4647")
ink <- "#191919"        # main text
ink2 <- "#666666"       # axis text, subtitles, reference lines
grid_col <- "#e7e7e7"
axis_col <- "#c2c2c2"
context_col <- "#d4d4d4" # grey points shown for context

theme_project <- function(base_size = 11) {
  theme_minimal(base_size = base_size) %+replace%
    theme(
      text = element_text(colour = ink),
      plot.title = element_text(face = "bold", size = rel(1.15), hjust = 0, margin = margin(b = 4)),
      plot.subtitle = element_text(colour = ink2, hjust = 0, margin = margin(b = 10)),
      plot.caption = element_text(colour = ink2, size = rel(0.8), hjust = 0, margin = margin(t = 8)),
      plot.title.position = "plot",
      plot.caption.position = "plot",
      axis.text = element_text(colour = ink2),
      axis.title = element_text(colour = ink2),
      axis.line.x = element_line(colour = axis_col, linewidth = 0.3),
      panel.grid.major = element_line(colour = grid_col, linewidth = 0.3),
      panel.grid.minor = element_blank(),
      strip.text = element_text(face = "bold", colour = ink, hjust = 0, margin = margin(b = 4)),
      legend.position = "top",
      legend.justification = "left",
      legend.title = element_blank(),
      legend.text = element_text(colour = ink2),
      plot.background = element_rect(fill = "white", colour = NA),
      plot.margin = margin(12, 16, 10, 12)
    )
}

save_fig <- function(plot, name, width = 8, height = 5) {
  ggsave(file.path(fig_dir, name), plot, width = width, height = height, dpi = 150, bg = "white")
  message("saved figures/", name)
}

# ---- Key numbers -----------------------------------------------------------
# Each step saves the numbers quoted in README.md and JOURNEY.md, so I can check
# the text against a fresh run.
key <- list()
note <- function(name, value) key[[name]] <<- value
write_key <- function(step) {
  out <- data.frame(name = names(key),
                    value = vapply(key, function(v) paste(format(v), collapse = "; "), ""))
  write.csv(out, file.path(out_dir, paste0(step, "_key_numbers.csv")), row.names = FALSE)
  message("saved outputs/", step, "_key_numbers.csv")
}
