#==============================================================================
# BLOCK 1: DATA
#==============================================================================

# load libraries
library(tidyverse)

# folder for all tables and figures
out_dir <- "F:/Users/Panke001/T2DM_aurum_sept2026/4_Output/R_tables_30d/"
dir.create(out_dir, showWarnings = FALSE)

# import the dataset, patid as text, empty cells and dots as missing
t2d <- read.delim("F:/Users/Panke001/T2DM_aurum_sept2026/4_Output/dataset_t2d_final_30d.txt",
                  colClasses = c(patid = "character"),
                  na.strings = c("", ".", "NA"))

# dates
t2d$indexdate <- as.Date(t2d$indexdate, format = "%d/%m/%Y")
t2d$diagn_date <- as.Date(t2d$diagn_date, format = "%d/%m/%Y")

# order of the treatment groups in all tables
group_levels <- c("All initiators", "MET", "SU", "DPP-4i", "GLP-1a", "SGLT-2i",
                  "Combo with SGLT-2i|GLP-1a", "Other Combo")

# main analysis: group, firstline and classes = 30 day window
year_dataset <- t2d %>%
  # keep only the studied groups (SAS already removed MEG, TZD and Other)
  filter(group %in% group_levels) %>%
  mutate(
    year = year(indexdate),
    # any SGLT-2i or GLP-1a in first-line treatment (alone or in combination)
    sglt2_any = ifelse(str_detect(firstline, "SGLT-2i"), 1, 0),
    glp1_any = ifelse(str_detect(firstline, "GLP-1a"), 1, 0),
    # CKD: eGFR below 60, albuminuria or a CKD code
    ckd_any = ifelse((!is.na(eGFR) & eGFR < 60) | albuminuria == 1 | ckd_code == 1, 1, 0),
    # CKD stage as text
    ckd_stage_cat = case_when(
      is.na(ckd_stage) ~ "Unknown (no eGFR)",
      ckd_stage == 0 ~ "0 (eGFR 90+, no CKD code)",
      ckd_stage == 1 ~ "1",
      ckd_stage == 2 ~ "2",
      ckd_stage == 3 ~ "3",
      ckd_stage == 4 ~ "4",
      ckd_stage == 5 ~ "5"),
    # UACR category as text
    uacr_cat_txt = case_when(
      is.na(uacr_cat) ~ "No UACR",
      uacr_cat == 1 ~ "A1 (<3 mg/mmol)",
      uacr_cat == 2 ~ "A2 (3-30 mg/mmol)",
      uacr_cat == 3 ~ "A3 (>30 mg/mmol)"),
    # data availability
    has_hba1c = ifelse(!is.na(HbA1c), 1, 0),
    has_bmi = ifelse(!is.na(BMI), 1, 0),
    has_egfr = ifelse(!is.na(eGFR), 1, 0),
    has_uacr = ifelse(!is.na(UACR), 1, 0),
    group = factor(group, levels = group_levels)
  )

# check: number of patients per group and year
table(year_dataset$group, year_dataset$year)
nrow(year_dataset)

# if everything is ok, remove t2d from the environment
rm(t2d)

#==============================================================================
# functions for the tables (counts 1-9 are shown as "<10")
#==============================================================================

# add "All initiators" rows and an "Overall" year column
add_totals <- function(data) {
  d <- data %>% mutate(group = as.character(group), year = as.character(year))
  d <- bind_rows(d, d %>% mutate(group = "All initiators"))
  d <- bind_rows(d, d %>% mutate(year = "Overall"))
  d %>% mutate(group = factor(group, levels = group_levels))
}

# number and percentage of initiators in each group per year
count_table <- function(data) {
  add_totals(data) %>%
    count(group, year, name = "N") %>%
    group_by(year) %>%
    mutate(total = sum(N[group %in% "All initiators"]),
           value = ifelse(N < 10, "<10", sprintf("%d (%.1f%%)", N, 100 * N / total))) %>%
    ungroup() %>%
    select(group, year, value) %>%
    pivot_wider(names_from = year, values_from = value) %>%
    arrange(group)
}

# n (%) of patients with var = 1
pct_table <- function(data, var) {
  add_totals(data) %>%
    group_by(group, year) %>%
    summarise(den = sum(!is.na(.data[[var]])),
              cases = sum(.data[[var]] == 1, na.rm = TRUE),
              .groups = "drop") %>%
    mutate(value = case_when(den == 0 ~ NA_character_,
                             cases > 0 & cases < 10 ~ "<10",
                             TRUE ~ sprintf("%d (%.1f%%)", cases, 100 * cases / den))) %>%
    select(group, year, value) %>%
    pivot_wider(names_from = year, values_from = value) %>%
    arrange(group)
}

# mean (SD = ...)
mean_table <- function(data, var) {
  add_totals(data) %>%
    group_by(group, year) %>%
    summarise(n_av = sum(!is.na(.data[[var]])),
              m = mean(.data[[var]], na.rm = TRUE),
              s = sd(.data[[var]], na.rm = TRUE),
              .groups = "drop") %>%
    mutate(value = case_when(n_av == 0 ~ NA_character_,
                             n_av < 10 ~ "<10 values",
                             TRUE ~ sprintf("%.1f (SD = %.1f)", m, s))) %>%
    select(group, year, value) %>%
    pivot_wider(names_from = year, values_from = value) %>%
    arrange(group)
}

# median (Q1-Q3)
median_table <- function(data, var) {
  add_totals(data) %>%
    group_by(group, year) %>%
    summarise(n_av = sum(!is.na(.data[[var]])),
              med = median(.data[[var]], na.rm = TRUE),
              q1 = quantile(.data[[var]], 0.25, na.rm = TRUE),
              q3 = quantile(.data[[var]], 0.75, na.rm = TRUE),
              .groups = "drop") %>%
    mutate(value = case_when(n_av == 0 ~ NA_character_,
                             n_av < 10 ~ "<10 values",
                             TRUE ~ sprintf("%.0f (%.0f-%.0f)", med, q1, q3))) %>%
    select(group, year, value) %>%
    pivot_wider(names_from = year, values_from = value) %>%
    arrange(group)
}

# n (%) of each category of a categorical variable
cat_table <- function(data, var) {
  add_totals(data) %>%
    mutate(category = .data[[var]]) %>%
    count(group, year, category) %>%
    group_by(group, year) %>%
    mutate(value = ifelse(n < 10, "<10", sprintf("%d (%.1f%%)", n, 100 * n / sum(n)))) %>%
    ungroup() %>%
    select(group, category, year, value) %>%
    pivot_wider(names_from = year, values_from = value) %>%
    arrange(group, category)
}

# save a table as a text file in the output folder
save_table <- function(table, name) {
  write.table(table, paste0(out_dir, name, ".txt"), sep = "\t", row.names = FALSE, quote = TRUE)
}

#==============================================================================
# functions for the line graphs
#==============================================================================

# style of the line graphs (grey background, panel names on the left, letters a, b, c)
line_style <- function(pl) {
  pl +
    theme_gray(base_size = 14) +
    theme(strip.placement = "outside",
          strip.background = element_blank(),
          strip.text = element_text(size = 14),
          axis.text.x = element_text(angle = 45, hjust = 1, vjust = 1, size = 9),
          legend.key.width = unit(1, "cm"))
}

# letter in the top left corner of each panel
panel_letters <- function(panels) {
  geom_text(data = tibble(panel = factor(panels, levels = panels), letter = letters[seq_along(panels)]),
            aes(x = -Inf, y = Inf, label = letter), hjust = -0.4, vjust = 1.3, size = 9,
            inherit.aes = FALSE)
}

#==============================================================================
# BLOCK 2: APPENDIX 2 - PATIENT CHARACTERISTICS
#==============================================================================

save_table(count_table(year_dataset),                    "table_2.01_initiators")
save_table(mean_table(year_dataset, "age"),              "table_2.02_age")
save_table(pct_table(year_dataset, "male_sex"),          "table_2.03_male")
save_table(mean_table(year_dataset, "BMI"),              "table_2.04_BMI")
save_table(pct_table(year_dataset, "obesity"),           "table_2.05_obesity")
save_table(mean_table(year_dataset, "HbA1c"),            "table_2.06_HbA1c")
save_table(pct_table(year_dataset, "CV_risk"),           "table_2.07_CV_risk")
save_table(pct_table(year_dataset, "CVD"),               "table_2.08_CVD")
save_table(pct_table(year_dataset, "thiazide_diur"),     "table_2.09_thiazide")
save_table(pct_table(year_dataset, "loop_diur"),         "table_2.10_loop_diuretics")
save_table(pct_table(year_dataset, "beta_block"),        "table_2.11_beta_blockers")
save_table(pct_table(year_dataset, "Ca_block"),          "table_2.12_Ca_blockers")
save_table(pct_table(year_dataset, "RAS_modul"),         "table_2.13_RAS")
save_table(pct_table(year_dataset, "lipid_low"),         "table_2.14_lipid_lowering")
save_table(cat_table(year_dataset, "ckd_stage_cat"),     "table_2.15_CKD_stage")
save_table(pct_table(year_dataset, "nephropathy"),       "table_2.16_nephropathy")
save_table(pct_table(year_dataset, "neuropathy"),        "table_2.17_neuropathy")
save_table(pct_table(year_dataset, "retinopathy"),       "table_2.18_retinopathy")
save_table(median_table(year_dataset, "officevisits"),   "table_2.19_office_visits")
save_table(median_table(year_dataset, "daysfromdiagn"),  "table_2.20_days_from_diagnosis")
save_table(pct_table(year_dataset, "heart_failure"),     "table_2.21_heart_failure")
save_table(mean_table(year_dataset, "eGFR"),             "table_2.22_eGFR")
save_table(cat_table(year_dataset, "uacr_cat_txt"),      "table_2.23_UACR_category")
save_table(pct_table(year_dataset, "albuminuria"),       "table_2.24_albuminuria")
save_table(pct_table(year_dataset, "has_hba1c"),         "table_2.25_HbA1c_available")
save_table(pct_table(year_dataset, "has_bmi"),           "table_2.26_BMI_available")
save_table(pct_table(year_dataset, "has_egfr"),          "table_2.27_eGFR_available")
save_table(pct_table(year_dataset, "has_uacr"),          "table_2.28_UACR_available")
save_table(pct_table(year_dataset, "ckd_any"),           "table_2.29_CKD_any_evidence")

# check one table
View(count_table(year_dataset))

#==============================================================================
# BLOCK 3: STACKED AREA FIGURE (Figure 3 and appendix figures)
#==============================================================================

# order of the layers from bottom to top
area_order <- c("SU", "DPP-4i", "GLP-1a", "Combo with SGLT-2i|GLP-1a", "Other Combo", "SGLT-2i", "MET")

# colours of the treatment groups
group_colours <- c("MET" = "#332288",
                   "SU" = "#44AA99",
                   "DPP-4i" = "#999933",
                   "GLP-1a" = "#DDCC77",
                   "SGLT-2i" = "#CC6677",
                   "Combo with SGLT-2i|GLP-1a" = "#882255",
                   "Other Combo" = "#AA4499")

# stacked area chart of first-line treatment per year
# y_max = top of the y axis; if empty, it is set just above all non-metformin groups
# metformin is then cut off and its percentage is written at the top with an arrow
# a number is only written if its layer is at least min_frac of the y axis high (0.03 = 3%)
# light layers (GLP-1a) get dark numbers, the first and last year are aligned inside the plot
stacked_area <- function(data, title = NULL, y_max = NULL, min_frac = 0.03, decimal = ".") {
  
  # percentage of initiators per group and year, groups with no patients = NA
  pct <- data %>%
    mutate(group = as.character(group)) %>%
    filter(group %in% area_order) %>%
    count(year, group) %>%
    group_by(year) %>%
    mutate(pct = 100 * n / sum(n)) %>%
    ungroup() %>%
    complete(year, group = area_order) %>%
    mutate(group = factor(group, levels = area_order),
           pct_area = ifelse(is.na(pct), 0, pct)) %>%
    arrange(year, group) %>%
    group_by(year) %>%
    mutate(label_y = cumsum(pct_area) - pct_area / 2) %>%
    ungroup()
  
  # top of the y axis
  if (is.null(y_max)) {
    other_max <- pct %>%
      filter(group != "MET") %>%
      group_by(year) %>%
      summarise(s = sum(pct_area)) %>%
      pull(s) %>%
      max()
    y_max <- min(100, ceiling((other_max + 4) / 5) * 5)
  }
  cut_top <- y_max < 100
  
  # labels: metformin near the top when it is cut off, no label when the layer is too thin
  pct <- pct %>%
    mutate(label_y = ifelse(group == "MET" & cut_top, y_max * 0.93, label_y),
           label = formatC(pct, format = "f", digits = 2, decimal.mark = decimal),
           label = ifelse(is.na(pct) | (pct_area < min_frac * y_max & group != "MET"), "", label),
           text_colour = ifelse(group == "GLP-1a", "black", "white"),
           hjust = case_when(year == min(year) ~ 0, year == max(year) ~ 1, TRUE ~ 0.5),
           year_label = case_when(year == min(year) ~ year + 0.05, year == max(year) ~ year - 0.05, TRUE ~ year))
  
  pl <- ggplot(pct, aes(x = year, y = pct_area, fill = group)) +
    geom_area(position = position_stack(reverse = TRUE)) +
    geom_text(aes(x = year_label, y = label_y, label = label, colour = text_colour, hjust = hjust),
              size = 3.2, show.legend = FALSE) +
    scale_colour_identity()
  
  if (cut_top) {
    arrows <- pct %>% distinct(year, year_label, hjust)
    pl <- pl + annotate("text", x = arrows$year_label, y = y_max * 0.975, label = "\u2191",
                        hjust = arrows$hjust, colour = "white", size = 4)
  }
  
  pl +
    scale_fill_manual(values = group_colours, breaks = rev(area_order), name = NULL) +
    scale_x_continuous(breaks = unique(pct$year), expand = c(0, 0)) +
    scale_y_continuous(labels = function(x) paste0(x, "%"), expand = c(0, 0)) +
    coord_cartesian(ylim = c(0, y_max)) +
    labs(title = title, x = NULL, y = "First line prescriptions") +
    theme_classic(base_size = 12) +
    theme(axis.text.x = element_text(angle = -60, hjust = 0, vjust = 1),
          legend.key.width = unit(1.2, "cm"))
}

# save a figure as png (for checking) and tiff (for the journal)
save_figure <- function(pl, name, width = 12, height = 6.5) {
  ggsave(paste0(out_dir, name, ".png"), pl, width = width, height = height, dpi = 300)
  ggsave(paste0(out_dir, name, ".tiff"), pl, width = width, height = height, dpi = 600, compression = "lzw")
}

# Figure 3: first-line treatment of all initiators (30 day window)
fig_3 <- stacked_area(year_dataset)
fig_3
save_figure(fig_3, "figure_3_first_line_30_days")

# Figure 4: age, CVD and CKD of initiators by treatment group, 2017-2025
fig4_panels <- c("Age", "Proportion of patients with CVD", "Proportion of patients with CKD")

fig4_data <- year_dataset %>%
  filter(year >= 2017) %>%
  group_by(year, group) %>%
  summarise(age = mean(age), cvd = mean(CVD), ckd = mean(ckd_any), .groups = "drop") %>%
  pivot_longer(c(age, cvd, ckd), names_to = "panel", values_to = "value") %>%
  mutate(panel = factor(case_when(panel == "age" ~ fig4_panels[1],
                                  panel == "cvd" ~ fig4_panels[2],
                                  panel == "ckd" ~ fig4_panels[3]), levels = fig4_panels),
         group = factor(group, levels = group_levels[-1]))

fig_4 <- ggplot(fig4_data, aes(x = year, y = value, colour = group)) +
  geom_line(linewidth = 1) +
  panel_letters(fig4_panels) +
  facet_wrap(~ panel, ncol = 2, scales = "free_y", strip.position = "left") +
  scale_colour_manual(values = group_colours) +
  scale_x_continuous(breaks = 2017:2025) +
  labs(x = "Year", y = NULL, colour = "Treatment")
fig_4 <- line_style(fig_4) + theme(legend.position = c(0.78, 0.25))
fig_4
save_figure(fig_4, "figure_4_age_CVD_CKD", width = 9, height = 10)

#==============================================================================
# BLOCK 4: APPENDIX 3 - TREND ANALYSIS
#==============================================================================

# names of the outcomes in tables and figures
outcome_labels <- c(sglt2_any = "Any SGLT-2i",
                    glp1_any  = "Any GLP-1a",
                    met_mono  = "Metformin monotherapy",
                    su_mono   = "SU monotherapy",
                    dpp4_mono = "DPP-4i monotherapy",
                    combo_any = "Any combination therapy")
outcomes <- names(outcome_labels)

# periods around the guidelines (2018 ADA/EASD consensus report, 2022 NICE update)
period_labels <- c("2013-2018", "2019-2021", "2022-2025")

# dataset for the models (patients with known sex)
trend_data <- year_dataset %>%
  filter(!is.na(male_sex)) %>%
  mutate(
    # outcomes
    met_mono  = ifelse(group == "MET", 1, 0),
    su_mono   = ifelse(group == "SU", 1, 0),
    dpp4_mono = ifelse(group == "DPP-4i", 1, 0),
    combo_any = ifelse(classes > 1, 1, 0),
    # calendar year (0 = 2013) and period
    year_c = year - 2013,
    period = cut(year, breaks = c(2012, 2018, 2021, 2025), labels = period_labels),
    # covariates, missing HbA1c and BMI as their own category
    age10 = age / 10,
    hba1c_cat = factor(case_when(is.na(HbA1c) ~ "Missing",
                                 HbA1c < 7 ~ "<7.0%",
                                 HbA1c < 8 ~ "7.0-7.9%",
                                 HbA1c < 9 ~ "8.0-8.9%",
                                 TRUE ~ "9.0%+"),
                       levels = c("<7.0%", "7.0-7.9%", "8.0-8.9%", "9.0%+", "Missing")),
    bmi_cat = factor(case_when(is.na(BMI) ~ "Missing",
                               BMI < 25 ~ "<25",
                               BMI < 30 ~ "25-29.9",
                               BMI < 35 ~ "30-34.9",
                               TRUE ~ "35+"),
                     levels = c("<25", "25-29.9", "30-34.9", "35+", "Missing"))
  )

# covariates for the adjusted models
covariates <- "age10 + male_sex + CVD + heart_failure + ckd_any + CV_risk + hba1c_cat + bmi_cat"

# odds ratio per year with 95% CI from a model, as text
or_text <- function(fit) {
  co <- summary(fit)$coefficients
  est <- co["year_c", "Estimate"]
  se  <- co["year_c", "Std. Error"]
  sprintf("%.2f (%.2f-%.2f)", exp(est), exp(est - 1.96 * se), exp(est + 1.96 * se))
}

# p-value as text
p_text <- function(p) {
  ifelse(p < 0.001, "<0.001", sprintf("%.3f", p))
}

# odds ratio per year for 2013-2025 and for each period, crude and adjusted,
# and p-value for the difference between periods (year-by-period interaction)
period_trend <- function(data, outs) {
  res <- tibble()
  for (out in outs) {
    for (model in c("Crude", "Adjusted")) {
      covs <- ifelse(model == "Crude", "", paste("+", covariates))
      row <- tibble(outcome = outcome_labels[out], model = model)
      
      # whole study period
      fit <- glm(as.formula(paste(out, "~ year_c", covs)), data = data, family = binomial)
      row[["2013-2025"]] <- or_text(fit)
      
      # each period separately
      for (p in period_labels) {
        fit_p <- glm(as.formula(paste(out, "~ year_c", covs)),
                     data = data %>% filter(period == p), family = binomial)
        row[[p]] <- or_text(fit_p)
      }
      
      # test: are the yearly trends different between periods
      fit_0 <- glm(as.formula(paste(out, "~ year_c + period", covs)), data = data, family = binomial)
      fit_1 <- glm(as.formula(paste(out, "~ year_c * period", covs)), data = data, family = binomial)
      row$p_difference <- p_text(anova(fit_0, fit_1, test = "LRT")[2, "Pr(>Chi)"])
      
      res <- bind_rows(res, row)
    }
  }
  res
}

# odds ratio per year for 2013-2025 only (adjusted), for the sensitivity analyses
overall_trend <- function(data, outs) {
  res <- tibble()
  for (out in outs) {
    fit <- glm(as.formula(paste(out, "~ year_c +", covariates)), data = data, family = binomial)
    res <- bind_rows(res, tibble(outcome = outcome_labels[out], OR_CI = or_text(fit)))
  }
  res
}

# Table 3.1 (takes several minutes)
table_3.1 <- period_trend(trend_data, outcomes)
View(table_3.1)
save_table(table_3.1, "table_3.1_trend_OR_by_period")

#==============================================================================
# BLOCK 5: APPENDIX 4 - PATIENTS WITH GUIDELINE INDICATIONS (Figure 5)
#==============================================================================

eligible <- list(
  "Established CVD"          = trend_data %>% filter(CVD == 1),
  "Heart failure"            = trend_data %>% filter(heart_failure == 1),
  "CKD"                      = trend_data %>% filter(ckd_any == 1),
  "High CV risk"             = trend_data %>% filter(CV_risk == 1),
  "Any guideline indication" = trend_data %>% filter(CVD == 1 | heart_failure == 1 | ckd_any == 1 | CV_risk == 1),
  "No guideline indication"  = trend_data %>% filter(CVD == 0 & heart_failure == 0 & ckd_any == 0 & CV_risk == 0)
)

eligible_or  <- tibble()
eligible_pct <- tibble()

for (i in seq_along(eligible)) {
  name <- names(eligible)[i]
  d <- eligible[[i]]
  file_name <- gsub(" ", "_", name)
  
  # Tables 4.1-4.6: first-line treatment per year in this population
  save_table(count_table(d), paste0("table_4.", i, "_first_line_", file_name))
  
  # odds ratio per year for any SGLT-2i (not for "Any guideline indication")
  if (name != "Any guideline indication") {
    eligible_or <- bind_rows(eligible_or,
                             period_trend(d, "sglt2_any") %>% mutate(population = name, n = nrow(d)))
  }
  
  # yearly percentage with any SGLT-2i and any GLP-1a
  eligible_pct <- bind_rows(eligible_pct,
                            d %>%
                              group_by(year) %>%
                              summarise(n = n(),
                                        sglt2 = 100 * mean(sglt2_any),
                                        glp1 = 100 * mean(glp1_any),
                                        .groups = "drop") %>%
                              mutate(population = name))
  
  # stacked area chart for this population
  pl <- stacked_area(d, paste("First-line treatment:", name))
  print(pl)
  save_figure(pl, paste0("figure_4.", i, "_", file_name))
}

# Table 4.7
table_4.7 <- eligible_or %>% select(population, n, model, everything(), -outcome)
View(table_4.7)
save_table(table_4.7, "table_4.7_SGLT2_trend_OR_eligible")
save_table(eligible_pct, "table_4.8_percent_SGLT2_GLP1_per_year_eligible")

# Figure 5: % with any SGLT-2i and any GLP-1a per year in each population
eligible_long <- eligible_pct %>%
  mutate(population = factor(population, levels = names(eligible))) %>%
  pivot_longer(c(sglt2, glp1), names_to = "treatment", values_to = "percent") %>%
  mutate(treatment = factor(ifelse(treatment == "sglt2", "Any SGLT-2i", "Any GLP-1a"),
                            levels = c("Any SGLT-2i", "Any GLP-1a")))

fig5_panels <- c("Any SGLT-2i", "Any GLP-1a")
eligible_long <- eligible_long %>% rename(panel = treatment)

fig_5 <- ggplot(eligible_long, aes(x = year, y = percent / 100, colour = population)) +
  geom_line(linewidth = 1) +
  panel_letters(fig5_panels) +
  facet_wrap(~ panel, ncol = 2, scales = "free_y", strip.position = "left",
             labeller = labeller(panel = c("Any SGLT-2i" = "Proportion starting any SGLT-2i",
                                           "Any GLP-1a" = "Proportion starting any GLP-1a"))) +
  scale_x_continuous(breaks = 2013:2025) +
  labs(x = "Year", y = NULL, colour = "Population")
fig_5 <- line_style(fig_5) + theme(legend.position = "bottom")
fig_5
save_figure(fig_5, "figure_5_SGLT2_GLP1_by_indication", width = 12, height = 6)

#==============================================================================
# BLOCK 6: APPENDIX 5 - SENSITIVITY ANALYSES
#==============================================================================

# treatment group and outcomes using the same-day (0) or 90 day window
window_data <- function(data, days) {
  data %>%
    mutate(group     = factor(.data[[paste0("group_", days)]], levels = group_levels),
           sglt2_any = ifelse(str_detect(.data[[paste0("firstline_", days)]], "SGLT-2i"), 1, 0),
           glp1_any  = ifelse(str_detect(.data[[paste0("firstline_", days)]], "GLP-1a"), 1, 0),
           combo_any = ifelse(.data[[paste0("classes_", days)]] > 1, 1, 0),
           met_mono  = ifelse(group == "MET", 1, 0),
           su_mono   = ifelse(group == "SU", 1, 0),
           dpp4_mono = ifelse(group == "DPP-4i", 1, 0)) %>%
    # removes the few patients with MEG, TZD or Other on the first day
    filter(!is.na(group))
}

data_0  <- window_data(trend_data, 0)
data_90 <- window_data(trend_data, 90)

# number of patients removed from the same-day analysis (MEG, TZD, Other on day 0)
nrow(trend_data) - nrow(data_0)

# Tables 5.1 and 5.2: group distribution per year
save_table(count_table(data_0),  "table_5.1_initiators_same_day")
save_table(count_table(data_90), "table_5.2_initiators_90_days")

# Table 5.3: yearly percentages under each window
window_pct <- bind_rows(
  data_0     %>% mutate(window = "Same day"),
  trend_data %>% mutate(window = "30 days (main)"),
  data_90    %>% mutate(window = "90 days")
) %>%
  group_by(window, year) %>%
  summarise(across(all_of(outcomes), ~ 100 * mean(.x)), .groups = "drop") %>%
  pivot_longer(all_of(outcomes), names_to = "outcome", values_to = "percent") %>%
  mutate(outcome = factor(outcome_labels[outcome], levels = outcome_labels),
         window = factor(window, levels = c("Same day", "30 days (main)", "90 days")))

table_5.3 <- window_pct %>%
  mutate(percent = sprintf("%.1f", percent)) %>%
  pivot_wider(names_from = year, values_from = percent) %>%
  arrange(outcome, window)
View(table_5.3)
save_table(table_5.3, "table_5.3_percent_per_year_by_window")

# at least 3 years of registration before index (main 30 day window)
long_lookback <- trend_data %>%
  filter(lookback_days >= 3 * 365.25)

# number and percentage of patients left
nrow(long_lookback)
nrow(long_lookback) / nrow(trend_data)

# Table 5.4: adjusted odds ratio per year (2013-2025) by window and registration requirement
table_5.4 <- overall_trend(data_0, outcomes) %>% rename("Same day" = OR_CI) %>%
  left_join(overall_trend(trend_data, outcomes) %>% rename("30 days (main)" = OR_CI), by = "outcome") %>%
  left_join(overall_trend(data_90, outcomes) %>% rename("90 days" = OR_CI), by = "outcome") %>%
  left_join(overall_trend(long_lookback, outcomes) %>% rename("3+ years registration" = OR_CI), by = "outcome")
View(table_5.4)
save_table(table_5.4, "table_5.4_trend_OR_by_window_and_lookback")

# Table 5.5: group distribution per year, 3+ years of registration
save_table(count_table(long_lookback), "table_5.5_initiators_3y_lookback")

# figures: stacked area charts for the sensitivity analyses
pl_0 <- stacked_area(data_0, "First-line treatment (same day)")
pl_90 <- stacked_area(data_90, "First-line treatment (90 days)")
pl_lookback <- stacked_area(long_lookback, "First-line treatment (3+ years registered before index)")
pl_0
pl_90
pl_lookback
save_figure(pl_0, "figure_5.1_same_day")
save_figure(pl_90, "figure_5.2_90_days")
save_figure(pl_lookback, "figure_5.5_3y_lookback")

# figure: yearly percentages of each outcome by window
pl_window <- ggplot(window_pct %>% rename(panel = outcome), aes(x = year, y = percent / 100, linetype = window)) +
  geom_line(linewidth = 1) +
  panel_letters(levels(window_pct$outcome)) +
  facet_wrap(~ panel, ncol = 3, scales = "free_y") +
  scale_x_continuous(breaks = 2013:2025) +
  labs(x = "Year", y = "Proportion of initiators", linetype = "Treatment window")
pl_window <- line_style(pl_window) +
  theme(strip.text = element_text(size = 12), legend.position = "bottom")
pl_window
save_figure(pl_window, "figure_5.3_trends_by_window", width = 12, height = 7)

