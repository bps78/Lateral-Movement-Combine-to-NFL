
# ============================================================
# DOES COMBINE LATERAL MOVEMENT TRANSLATE TO THE NFL?
# NFL BIG DATA BOWL 2027 DATA
# ============================================================


# 1. PACKAGES AND FILE PATHS ----------------------------------

library(data.table)
library(dplyr)
library(tidyr)
library(ggplot2)
library(knitr)

# CHANGE THIS to the folder containing your CSV files
data_dir <- "~/Documents/nfl-big-data-bowl-2027"

# Folder for processed tracking files
output_dir <- file.path(data_dir, "processed")
dir.create(output_dir, showWarnings = FALSE, recursive = TRUE)

# File helper functions
raw <- function(filename) {
  file.path(data_dir, filename)
}

outp <- function(filename) {
  file.path(output_dir, filename)
}

read_fast <- function(filename) {
  fread(raw(filename), integer64 = "double")
}


# 2. LOAD DATA -----------------------------------------------

players          <- read_fast("players.csv")
player_play      <- read_fast("player_play.csv")
combine_tracking <- read_fast("combine_tracking.csv")
combine_results  <- read_fast("combine_results.csv")


# 3. IDENTIFY COMBINE OFFENSIVE LINEMEN ----------------------

ol_ids <- combine_tracking |>
  dplyr::filter(drill_type == "SKILL_DRILLS_OL") |>
  dplyr::distinct(nfl_id) |>
  dplyr::pull(nfl_id)

length(ol_ids)

combine_tracking |>
  dplyr::filter(nfl_id %in% ol_ids) |>
  dplyr::count(drill_name) |>
  kable(caption = "Tracking frames per drill for Combine linemen")


# 4. MERGE DRILL NAMES AND REMOVE BALL ROWS ------------------

combine_ol <- combine_tracking |>
  dplyr::filter(entity_type != "BALL", nfl_id %in% ol_ids) |>
  dplyr::mutate(
    drill_name = gsub(
      "PASS_PRO-MIRROR_DRILL",
      "PASS_PRO_MIRROR_DRILL",
      drill_name
    ),
    drill = dplyr::case_when(
      grepl("MIRROR", drill_name) ~ "mirror",
      grepl("WAVE", drill_name) ~ "wave",
      TRUE ~ NA_character_
    )
  ) |>
  dplyr::filter(!is.na(drill))


# 5. IDENTIFY NFL PASS-BLOCK SNAPS ---------------------------

pass_block <- player_play |>
  dplyr::filter(
    nfl_id %in% ol_ids,
    !is.na(pressure_allowed),
    lined_up_position %in% c("T", "G", "C")
  ) |>
  dplyr::mutate(
    pressure = as.numeric(
      pressure_allowed %in% c(TRUE, 1, "TRUE", "True")
    )
  )

nrow(pass_block)


# 6. FILTER NFL GAME TRACKING --------------------------------

keep_cols <- c(
  "game_id", "play_id", "nfl_id", "time",
  "x", "y", "s", "a", "dir", "event"
)

load_season <- function(year) {
  
  rds <- outp(paste0("ol_tracking_", year, ".rds"))
  
  if (file.exists(rds)) {
    return(readRDS(rds))
  }
  
  trk <- fread(
    raw(paste0("game_tracking_", year, ".csv")),
    integer64 = "double"
  )
  
  trk <- trk[nfl_id %in% ol_ids]
  
  trk <- as.data.frame(trk) |>
    dplyr::semi_join(
      pass_block,
      by = c("game_id", "play_id", "nfl_id")
    ) |>
    dplyr::select(dplyr::any_of(keep_cols))
  
  saveRDS(trk, rds)
  
  trk
}

# Load and combine the three seasons
ol_tracking <- dplyr::bind_rows(
  lapply(2023:2025, load_season)
)


# 7. CALCULATE COMBINE LATERAL SPEED METRICS -----------------

combine_lateral <- combine_ol |>
  dplyr::group_by(nfl_id, drill, attempt) |>
  dplyr::summarise(
    peak_speed = max(s, na.rm = TRUE),
    avg_speed = mean(s, na.rm = TRUE),
    .groups = "drop"
  ) |>
  dplyr::group_by(nfl_id, drill) |>
  dplyr::slice_max(
    order_by = peak_speed,
    n = 1,
    with_ties = FALSE
  ) |>
  dplyr::ungroup() |>
  dplyr::select(-attempt) |>
  tidyr::pivot_wider(
    names_from = drill,
    values_from = c(peak_speed, avg_speed)
  ) |>
  dplyr::filter(
    !is.na(peak_speed_wave),
    !is.na(peak_speed_mirror)
  )

nrow(combine_lateral)


# 8. CALCULATE NFL LATERAL SPEED -----------------------------

fps <- 10

lateral_by_play <- ol_tracking |>
  dplyr::group_by(game_id, play_id, nfl_id) |>
  dplyr::arrange(time, .by_group = TRUE) |>
  dplyr::mutate(
    frame = dplyr::row_number(),
    
    snap_frame = frame[which(event == "ball_snap")[1]],
    
    lat_speed = abs(y - dplyr::lag(y)) * fps,
    
    xy_speed = sqrt(
      (x - dplyr::lag(x))^2 +
        (y - dplyr::lag(y))^2
    ) * fps
  ) |>
  dplyr::filter(
    !is.na(snap_frame),
    frame > snap_frame,
    frame <= snap_frame + 2 * fps
  ) |>
  dplyr::filter(lat_speed <= 8) |>
  dplyr::summarise(
    avg_lat_speed = mean(lat_speed),
    peak_lat_speed = max(lat_speed),
    s_reported = mean(s),
    s_from_xy = mean(xy_speed),
    .groups = "drop"
  )

# Validate the 10 Hz tracking assumption
c(
  reported_speed = mean(lateral_by_play$s_reported),
  speed_from_xy = mean(lateral_by_play$s_from_xy)
)


# 8.1 ANIMATED PLAY AND COMBINE EXAMPLE ------------------

demo_play <- pass_block |> filter(nfl_id == 55891) |> head(, n = 1)

demo_combine <- combine_ol |> filter(nfl_id == 55891) |> filter(drill == "mirror")

demo_game_track = ol_tracking |> 
  filter(nfl_id == demo_play$nfl_id) |> 
  filter(game_id == demo_play$game_id) |> 
  filter(play_id == demo_play$play_id)


library(magick)
animate_player <- function(year, gameid, playid, nflid, xlow = 0, xhigh = 120, fps = 10) {
  player_name = players |> filter(nfl_id == nflid) |> select(display_name)
  play_desc = player_play |> filter(game_id == gameid) |> filter(play_id == playid) |> filter(nfl_id == nflid) |> select(play_description)
  
  player <- ol_tracking |>
    filter(
      game_id == gameid,
      play_id == playid,
      nfl_id == nflid
    ) |>
    arrange(time)
  
  # Find snap timestamp from the full play tracking data
  snap_time <- ol_tracking |>
    filter(
      game_id == gameid,
      play_id == playid,
      event == "ball_snap"
    ) |>
    pull(time) |>
    first()
  
  if (is.na(snap_time)) {
    stop("No ball_snap event found for this play.")
  }
  
  # Keep first 2 seconds after snap
  player <- player |>
    filter(time >= snap_time, time <= snap_time + 2) |>
    mutate(
      elapsed_time = as.numeric(difftime(time, snap_time, units = "secs")),
      frameId = row_number()
    ) |>
    as.data.frame()
  player <- as.data.frame(player)
  player <- player[order(player$frameId), ]
  
  if (nrow(player) == 0) {
    stop("No tracking data found for this player and play.")
  }
  
  # 3. Create the field
  yard_labels <- data.frame(
    x = seq(20, 100, by = 10),
    label = c(10, 20, 30, 40, 50, 40, 30, 20, 10)
  )
  
  field <- ggplot() +
    annotate(
      "rect",
      xmin = 0, xmax = 120,
      ymin = 0, ymax = 53.3,
      fill = "#267D43"
    ) +
    # Left end zone
    annotate(
      "rect",
      xmin = 0, xmax = 10,
      ymin = 0, ymax = 53.3,
      fill = "lightgreen"
    ) +
    # Right end zone
    annotate(
      "rect",
      xmin = 110, xmax = 120,
      ymin = 0, ymax = 53.3,
      fill = "lightgreen"
    ) +
    geom_vline(
      xintercept = seq(10, 110, 10),
      color = "white",
      alpha = 0.5
    ) +
    # Bottom yard numbers
    geom_text(
      data = yard_labels,
      aes(x = x, y = 5, label = label),
      color = "white",
      size = 5,
      fontface = "bold"
    ) +
    # Top yard numbers
    geom_text(
      data = yard_labels,
      aes(x = x, y = 53.3 - 5, label = label),
      color = "white",
      size = 5,
      fontface = "bold",
      angle = 180
    ) +
    coord_fixed(
      xlim = c(xlow, xhigh),
      ylim = c(0, 53.3),
      expand = FALSE
    ) +
    theme_void() +
    labs(
      title = player_name,
      subtitle = play_desc
    )
  
  # 4. Generate animation frames
  frames <- image_graph(width = 1000, height = 550, res = 100)
  
  for (i in seq_len(nrow(player))) {
    
    p <- field +
      geom_path(
        data = player[1:i, ],
        aes(x = x, y = y),
        color = "yellow",
        linewidth = 1
      ) +
      geom_point(
        data = player[i, , drop = FALSE],
        aes(x = x, y = y),
        color = "red",
        size = 5
      )
    
    print(p)
  }
  
  dev.off()
  
  # 5. Create GIF
  animation <- image_animate(frames, fps = fps)
  
  return(animation)
}

animate_combine <- function(data, xlow = 0, xhigh = 120, ylow = 0, yhigh = 53.3, fps = 10) {
  
  player <- data
  player <- player |> mutate(frameId = dense_rank(time))
  player <- as.data.frame(player)
  player <- player[order(player$frameId), ]
  
  if (nrow(player) == 0) {
    stop("No tracking data found for this player and play.")
  }
  
  # 3. Create the field
  yard_labels <- data.frame(
    x = seq(20, 100, by = 10),
    label = c(10, 20, 30, 40, 50, 40, 30, 20, 10)
  )
  
  field <- ggplot() +
    annotate(
      "rect",
      xmin = 0, xmax = 120,
      ymin = 0, ymax = 53.3,
      fill = "#267D43"
    ) +
    # Left end zone
    annotate(
      "rect",
      xmin = 0, xmax = 10,
      ymin = 0, ymax = 53.3,
      fill = "lightgreen"
    ) +
    # Right end zone
    annotate(
      "rect",
      xmin = 110, xmax = 120,
      ymin = 0, ymax = 53.3,
      fill = "lightgreen"
    ) +
    geom_vline(
      xintercept = seq(10, 110, 10),
      color = "white",
      alpha = 0.5
    ) +
    # Bottom yard numbers
    geom_text(
      data = yard_labels,
      aes(x = x, y = 5, label = label),
      color = "white",
      size = 5,
      fontface = "bold"
    ) +
    # Top yard numbers
    geom_text(
      data = yard_labels,
      aes(x = x, y = 53.3 - 5, label = label),
      color = "white",
      size = 5,
      fontface = "bold",
      angle = 180
    ) +
    coord_fixed(
      xlim = c(xlow, xhigh),
      ylim = c(ylow, yhigh),
      expand = FALSE
    ) +
    theme_void()
  
  # 4. Generate animation frames
  frames <- image_graph(width = 1000, height = 550, res = 100)
  
  for (i in seq_len(nrow(player))) {
    
    p <- field +
      geom_path(
        data = player[1:i, ],
        aes(x = x, y = y),
        color = "yellow",
        linewidth = 1
      ) +
      geom_point(
        data = player[i, , drop = FALSE],
        aes(x = x, y = y),
        color = "red",
        size = 5
      )
    
    print(p)
  }
  
  dev.off()
  
  # 5. Create GIF
  animation <- image_animate(frames, fps = fps)
  
  return(animation)
}

animate_speed <- function(data, fps = 10, pause = 2, combine = FALSE) {
  
  if(!combine){
    snap_time <- data |>
      filter(event == "ball_snap") |>
      pull(time) |>
      first()
    
    if (is.na(snap_time)) {
      stop("No ball_snap event found in tracking data.")
    }
    
    data <- data |>
      filter(time >= snap_time, time <= snap_time + 2) |>
      arrange(time) |>
      mutate(
        elapsed_time = as.numeric(difftime(time, snap_time, units = "secs")),
        frameId = row_number()
      )
  }else{
    data <- data |>
      arrange(time) |>
      mutate(
        elapsed_time = as.numeric(difftime(time, first(time), units = "secs")),
        frameId = row_number()
      )
    data <- data |> filter(elapsed_time <= 7)
  }
  
  max_speed <- data |> filter(s == max(data$s))
  
  if (nrow(data) == 0) {
    stop("No tracking data found in the first 2 seconds.")
  }
  
  # Consistent y-axis limits
  y_limits <- range(data$s, na.rm = TRUE)
  
  if (diff(y_limits) == 0) {
    y_limits <- y_limits + c(-0.5, 0.5)
  }
  
  frames <- image_graph(width = 1000, height = 550, res = 100)
  
  for (i in seq_len(nrow(data))) {
    
    current <- data[i, ]
    
    p <- ggplot(data[1:i, ], aes(x = elapsed_time, y = s)) +
      
      geom_line(
        color = "steelblue",
        linewidth = 1.2
      ) +
      
      geom_point(
        data = current,
        color = "orange",
        size = 3
      ) +
      
      geom_vline(
        xintercept = current$elapsed_time,
        linetype = "dashed",
        color = "gray40"
      ) +
      
      geom_hline(
        yintercept = mean(data$s),
        linetype = "dashed",
        color = "darkgreen"
      ) + 
      
      geom_point(
        data = max_speed,
        color = "red",
        size = 3
      ) +
      
      annotate(
        "text",
        x = 2,
        y = Inf,
        label = paste0("Speed: ", round(current$s, 2), " yd/s"),
        hjust = 1.1,
        vjust = 1.5,
        size = 5
      ) +
      
      scale_x_continuous(
        limits = if (combine) {
          c(0, max(data$elapsed_time, na.rm = TRUE))
        } else {
          c(0, 2)
        },
        breaks = if (combine) {
          seq(0, max(data$elapsed_time, na.rm = TRUE), by = 2)
        } else {
          seq(0, 2, by = 0.25)
        }
      ) +
      
      scale_y_continuous(
        limits = y_limits
      ) +
      
      labs(
        title = ifelse(combine, "Player Speed", "Player Speed: First 2 Seconds After Snap"),
        x = ifelse(combine, "Seconds", "Seconds After Snap"),
        y = "Speed (yd/s)"
      ) +
      
      theme_minimal(base_size = 16)
    
    print(p)
  }
  
  dev.off()
  
  # Animate and add pause at the end
  animation <- image_animate(frames, fps = fps)
  
  # Duplicate final frame to create pause
  final_frame <- animation[length(animation)]
  
  pause_frames <- rep(
    list(final_frame),
    times = pause * fps
  )
  
  animation <- image_join(c(
    as.list(animation),
    pause_frames
  ))
  
  image_animate(animation, fps = fps)
}

combine_animations <- function(animation1, animation2, fps = 10) {
  
  # Coalesce animations to ensure each frame is fully rendered
  animation1 <- image_coalesce(animation1)
  animation2 <- image_coalesce(animation2)
  
  # Extract individual frames as single-frame images
  frames1 <- lapply(
    seq_len(length(animation1)),
    function(i) image_crop(animation1[i], geometry = "0x0+0+0")
  )
  
  frames2 <- lapply(
    seq_len(length(animation2)),
    function(i) image_crop(animation2[i], geometry = "0x0+0+0")
  )
  
  n_frames <- max(length(frames1), length(frames2))
  
  # Hold the final frame of the shorter animation
  if (length(frames1) < n_frames) {
    frames1 <- c(
      frames1,
      rep(list(tail(frames1, 1)[[1]]),
          n_frames - length(frames1))
    )
  }
  
  if (length(frames2) < n_frames) {
    frames2 <- c(
      frames2,
      rep(list(tail(frames2, 1)[[1]]),
          n_frames - length(frames2))
    )
  }
  
  # Resize and combine corresponding frames
  combined_frames <- image_join(
    lapply(seq_len(n_frames), function(i) {
      
      left <- image_resize(frames1[[i]], "800x440!")
      right <- image_resize(frames2[[i]], "800x440!")
      
      image_append(c(left, right))
    })
  )
  
  # Create final GIF
  image_animate(combined_frames, fps = fps)
  
  combined <- image_animate(combined_frames, fps = fps)
  
  pause_frames <- rep(
    list(combined[length(combined)]),
    times = 2 * fps
  )
  
  image_animate(
    image_join(c(as.list(combined), pause_frames)),
    fps = fps
  )
}



field_anim = animate_player(2025, demo_play$game_id, demo_play$play_id, demo_play$nfl_id, 40, 60)
speed_anim = animate_speed(demo_game_track)
combine_animations(field_anim, speed_anim)


combine_anim = animate_combine(demo_combine, 40,55,10,43.3)
combine_speed = animate_speed(demo_combine, combine = TRUE)
combine_animations(combine_anim, combine_speed)


# 9. BUILD THE FINAL ANALYSIS DATASET ------------------------

# Determine each player's primary position
pos_mode <- pass_block |>
  dplyr::count(nfl_id, lined_up_position) |>
  dplyr::group_by(nfl_id) |>
  dplyr::slice_max(
    n,
    n = 1,
    with_ties = FALSE
  ) |>
  dplyr::ungroup() |>
  dplyr::select(
    nfl_id,
    position = lined_up_position
  )


# Calculate NFL lateral speed and pressure rate
nfl_lateral <- lateral_by_play |>
  dplyr::left_join(
    pass_block |>
      dplyr::select(game_id, play_id, nfl_id, pressure),
    by = c("game_id", "play_id", "nfl_id")
  ) |>
  dplyr::group_by(nfl_id) |>
  dplyr::summarise(
    n_snaps = dplyr::n(),
    nfl_avg_lat = mean(avg_lat_speed),
    pressure_rate = mean(pressure, na.rm = TRUE),
    .groups = "drop"
  )


# Combine player names and weigh-in information
player_info <- players |>
  dplyr::select(nfl_id, display_name) |>
  dplyr::left_join(
    combine_results |>
      dplyr::select(
        nfl_id,
        weight = combine_weight
      ),
    by = "nfl_id"
  )


# Merge all datasets
analysis <- combine_lateral |>
  dplyr::inner_join(nfl_lateral, by = "nfl_id") |>
  dplyr::left_join(pos_mode, by = "nfl_id") |>
  dplyr::left_join(player_info, by = "nfl_id") |>
  dplyr::filter(
    n_snaps >= 100,
    !is.na(weight)
  ) |>
  dplyr::mutate(
    position = factor(
      position,
      levels = c("T", "G", "C")
    )
  )

saveRDS(analysis, outp("analysis.rds"))

# Sample size checks
nrow(analysis)
table(analysis$position)
sum(analysis$n_snaps)


# 10. DESCRIPTIVE STATISTICS ---------------------------------

summary_vars <- c(
  "Wave drill, peak speed (yd/s)" = "peak_speed_wave",
  "Wave drill, average speed (yd/s)" = "avg_speed_wave",
  "Mirror drill, peak speed (yd/s)" = "peak_speed_mirror",
  "Mirror drill, average speed (yd/s)" = "avg_speed_mirror",
  "NFL lateral speed, first 2 s (yd/s)" = "nfl_avg_lat",
  "Pressure allowed rate" = "pressure_rate",
  "Weight (lbs)" = "weight"
)

data.frame(
  variable = names(summary_vars),
  mean = sapply(
    summary_vars,
    function(v) mean(analysis[[v]])
  ),
  sd = sapply(
    summary_vars,
    function(v) sd(analysis[[v]])
  ),
  min = sapply(
    summary_vars,
    function(v) min(analysis[[v]])
  ),
  max = sapply(
    summary_vars,
    function(v) max(analysis[[v]])
  ),
  row.names = NULL
) |>
  kable(
    digits = 3,
    caption = "Summary of the final sample"
  )


# 11. BOOTSTRAP FUNCTIONS AND COMBINE REGRESSIONS ------------

B <- 2000

combine_vars <- c(
  "peak_speed_wave",
  "avg_speed_wave",
  "peak_speed_mirror",
  "avg_speed_mirror"
)

# Bootstrap confidence intervals
boot_ci <- function(df, stat_fn, B = 2000) {
  
  est <- stat_fn(df)
  
  reps <- replicate(
    B,
    stat_fn(df[sample(nrow(df), replace = TRUE), ])
  )
  
  c(
    estimate = est,
    lower = unname(
      quantile(reps, 0.025, na.rm = TRUE)
    ),
    upper = unname(
      quantile(reps, 0.975, na.rm = TRUE)
    )
  )
}


# Adjusted regression slope
adj_slope <- function(df, var) {
  
  df$z <- (
    df[[var]] - mean(df[[var]])
  ) / sd(df[[var]])
  
  coef(
    lm(
      nfl_avg_lat ~ z + weight + position,
      data = df
    )
  )[["z"]]
}


# Run correlations and adjusted regressions
results <- dplyr::bind_rows(
  lapply(combine_vars, function(v) {
    
    r <- boot_ci(
      analysis,
      function(d) cor(d[[v]], d$nfl_avg_lat),
      B
    )
    
    b <- boot_ci(
      analysis,
      function(d) adj_slope(d, v),
      B
    )
    
    fit <- lm(
      reformulate(
        c(
          paste0("scale(", v, ")"),
          "weight",
          "position"
        ),
        "nfl_avg_lat"
      ),
      data = analysis
    )
    
    data.frame(
      combine_measure = v,
      r = r["estimate"],
      r_lower = r["lower"],
      r_upper = r["upper"],
      r_pvalue = cor.test(
        analysis[[v]],
        analysis$nfl_avg_lat
      )$p.value,
      adj_slope = b["estimate"],
      slope_lower = b["lower"],
      slope_upper = b["upper"],
      adj_r2 = summary(fit)$adj.r.squared
    )
  })
)

rownames(results) <- NULL


# 12. PRESSURE-ALLOWED ANALYSIS ------------------------------

# Correlation and bootstrap confidence interval
press_r <- boot_ci(
  analysis,
  function(d) cor(
    d$nfl_avg_lat,
    d$pressure_rate
  ),
  B
)

# Adjusted regression model
press_fit <- lm(
  pressure_rate ~ scale(nfl_avg_lat) + weight + position,
  data = analysis
)


# 13. COMBINE DRILL PREDICTIVE VALIDITY RESULTS --------------

kable(
  results,
  digits = 3,
  caption = paste(
    "Combine measures vs NFL lateral speed",
    "(95% bootstrap CIs, slope per 1 SD)"
  )
)


# Compare weight/position-only model with full model
base_fit <- lm(
  nfl_avg_lat ~ weight + position,
  data = analysis
)

summary(base_fit)$adj.r.squared


full_fit <- lm(
  nfl_avg_lat ~
    scale(avg_speed_wave) +
    scale(avg_speed_mirror) +
    weight +
    position,
  data = analysis
)

summary(full_fit)


# 14. PLAYER-LEVEL COMBINE VS NFL COMPARISON -----------------

main_var <- "avg_speed_mirror"

fit_simple <- lm(
  reformulate(main_var, "nfl_avg_lat"),
  data = analysis
)

analysis$resid <- resid(fit_simple)

# Identify representative player examples
examples <- dplyr::bind_rows(
  
  analysis |>
    dplyr::slice_max(
      resid,
      n = 1
    ) |>
    dplyr::mutate(
      type = "NFL faster than Combine predicts"
    ),
  
  analysis |>
    dplyr::slice_min(
      resid,
      n = 1
    ) |>
    dplyr::mutate(
      type = "NFL slower than Combine predicts"
    ),
  
  analysis |>
    dplyr::slice_min(
      abs(resid),
      n = 1
    ) |>
    dplyr::mutate(
      type = "Combine and NFL line up"
    )
)


# Scatterplot: Combine mirror speed vs NFL lateral speed
ggplot(
  analysis,
  aes(
    x = .data[[main_var]],
    y = nfl_avg_lat
  )
) +
  geom_point(
    aes(color = position),
    size = 2.5,
    alpha = 0.8
  ) +
  geom_smooth(
    method = "lm",
    se = TRUE,
    color = "black"
  ) +
  geom_text(
    data = examples,
    aes(label = display_name),
    vjust = -1,
    size = 3.5
  ) +
  labs(
    x = "Combine mirror drill average speed, best attempt (yd/s)",
    y = "NFL lateral speed, first 2 s after snap (yd/s)",
    color = "Position",
    title = paste(
      "Combine Lateral Speed vs NFL",
      "Pass-Protection Lateral Speed"
    )
  ) +
  theme_minimal(base_size = 13)


# 15. REGRESSION COEFFICIENT PLOT ----------------------------

ggplot(
  results,
  aes(
    x = adj_slope,
    y = combine_measure
  )
) +
  geom_vline(
    xintercept = 0,
    linetype = "dashed"
  ) +
  geom_errorbar(
    aes(
      xmin = slope_lower,
      xmax = slope_upper
    ),
    width = 0.2,
    orientation = "y"
  ) +
  geom_point(size = 3) +
  labs(
    x = paste(
      "Change in NFL lateral speed per 1 SD of Combine measure",
      "(controlling for weight and position, 95% bootstrap CI)",
      sep = "\n"
    ),
    y = NULL,
    title = "Which Combine Measures Carry Over?"
  ) +
  theme_minimal(base_size = 13)


# 16. CORRELATIONS BETWEEN COMBINE DRILLS --------------------

kable(
  cor(analysis[, combine_vars]),
  digits = 2,
  caption = "Correlations between the four Combine measures"
)


# 17. NFL LATERAL SPEED VS PRESSURE ALLOWED ------------------

# Bootstrap correlation results
press_r

# Regression summary
summary(press_fit)


# Scatterplot: NFL lateral speed vs pressure rate
ggplot(
  analysis,
  aes(
    x = nfl_avg_lat,
    y = pressure_rate
  )
) +
  geom_point(
    aes(color = position),
    size = 2.5,
    alpha = 0.8
  ) +
  geom_smooth(
    method = "lm",
    color = "black"
  ) +
  scale_y_continuous(
    labels = scales::percent
  ) +
  labs(
    x = "NFL lateral speed (yd/s)",
    y = "Pressure allowed rate",
    color = "Position",
    title = "Is Lateral Speed in Pass Pro Linked to Pressure Allowed?"
  ) +
  theme_minimal(base_size = 13)


# 18. PLAYER EXAMPLES ----------------------------------------

examples |>
  dplyr::select(
    display_name,
    position,
    weight,
    avg_speed_mirror,
    nfl_avg_lat,
    n_snaps,
    pressure_rate,
    type
  ) |>
  kable(
    digits = 3,
    caption = "Player examples"
  )


# ============================================================
# END OF ANALYSIS
# ============================================================
