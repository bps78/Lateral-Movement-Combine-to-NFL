
# Does Combine Lateral Movement Translate to the NFL?

![R](https://img.shields.io/badge/Language-R-276DC3?logo=r&logoColor=white)
![NFL](https://img.shields.io/badge/Data-NFL%20Big%20Data%20Bowl-blue)
![Modeling](https://img.shields.io/badge/Methods-Regression%20%7C%20Bootstrap-green)
![Sport](https://img.shields.io/badge/Sport-Football-darkgreen)

## Project Overview

Do offensive linemen who demonstrate superior lateral quickness at the NFL Scouting Combine maintain that advantage in actual NFL pass protection?

This project investigates whether performance in the Combine's **Five-Yard Wave Drill** and **Pass-Pro Mirror Drill** translates to lateral movement ability during NFL games.

Using NFL Big Data Bowl 2027 tracking data, we analyzed 88 offensive linemen across the 2023–2025 draft classes, comparing Combine drill performance against in-game lateral speed during the first two seconds after the snap.

We also investigate whether in-game lateral movement is associated with pass protection effectiveness, measured by the rate at which offensive linemen allow quarterback pressure.

## Key Findings

- **Combine drills do not predict NFL lateral speed.** None of the four measures of Combine lateral speed demonstrated a statistically significant relationship with in-game lateral movement after controlling for player weight and position.
- **The two Combine drills measure different things.** Performance in the wave and mirror drills was only weakly correlated, suggesting that drill performance may reflect drill-specific execution rather than a consistent athletic trait.
- **In-game lateral speed is associated with better pass protection.** Faster-moving offensive linemen allowed pressure less frequently, even after accounting for weight and position.
- A one-standard-deviation increase in NFL lateral speed was associated with approximately **0.6 fewer pressures allowed per 100 pass-blocking snaps**, compared with an average pressure rate of 8.1%.

## Data

Data was obtained from the [NFL Big Data Bowl 2027 Kaggle competition](https://www.kaggle.com/competitions/nfl-big-data-bowl-2027), combining Combine tracking, official Combine results, and NFL game tracking.

| Dataset Characteristic | Value |
|---|---:|
| Draft Classes | 2023–2025 |
| Initial Combine Offensive Linemen | 121 |
| Final Analytical Sample | 88 |
| Tackles | 34 |
| Guards | 40 |
| Centers | 14 |
| Tracked Pass-Blocking Snaps | 58,294 |
| Tracking Frequency | 10 Hz |

The analysis incorporates five primary data sources:

- `combine_tracking.csv`: Frame-by-frame Combine drill tracking.
- `combine_results.csv`: Official Combine measurements, including player weight.
- `players.csv`: Player identification and names.
- `player_play.csv`: Player-level play information, including pressure allowed.
- `game_tracking_*.csv`: Frame-by-frame NFL game tracking data.

## Methodology

### 1. Combine Data Processing

Identified offensive linemen using the `SKILL_DRILLS_OL` drill classification and isolated the Five-Yard Wave and Pass-Pro Mirror drills.

For each player and drill:

- Calculated peak speed and average speed for each attempt.
- Selected the best attempt based on maximum peak speed.
- Extracted four Combine movement metrics: peak and average speed for each drill.
- Standardized drill naming conventions across draft classes.

### 2. NFL In-Game Movement Metrics

Processed NFL tracking data to quantify lateral movement during pass protection.

For each pass-blocking snap:

1. Identified the frame corresponding to the `ball_snap` event.
2. Extracted the first 20 frames following the snap (two seconds).
3. Calculated lateral speed using changes in the player's y-coordinate.
4. Removed extreme speeds exceeding 8 yards per second to eliminate tracking glitches.
5. Calculated average lateral speed for each snap.

Player-level NFL lateral speed was calculated by averaging across all qualifying pass-blocking snaps.

### 3. Dataset Construction

Combined Combine measurements with NFL tracking and player performance data.

Included players who:
- Participated in both the wave and mirror drills.
- Played at least 100 tracked pass-blocking snaps.
- Had an available Combine weight measurement.

Position was categorized by each player's most frequently recorded pass-blocking alignment (tackle, guard, or center).

### 4. Statistical Analysis

Evaluated the relationship between Combine performance and NFL lateral speed using correlation analysis and multiple linear regression.

Four separate regression models evaluated the relationship between each Combine movement metric and NFL lateral speed, controlling for:

- Player weight
- Offensive line position

Combine metrics were standardized so regression coefficients represent the change in NFL lateral speed associated with a one-standard-deviation increase in drill performance.

**Uncertainty Estimation**

Implemented 2,000 bootstrap resamples to estimate 95% confidence intervals for correlations and adjusted regression coefficients.

### 5. Pass Protection Effectiveness

As a secondary analysis, investigated whether NFL lateral speed was associated with the frequency of pressures allowed.

Fit a multiple linear regression model using:

- Standardized NFL lateral speed
- Player weight
- Offensive line position

This analysis evaluates whether in-game lateral movement is associated with a meaningful pass protection outcome.

## Results

### Combine Performance vs. NFL Lateral Speed

None of the four Combine metrics significantly predicted in-game lateral speed.

| Combine Metric | Correlation | Adjusted Slope (yd/s) | 95% CI |
|---|---:|---:|---:|
| Wave — Peak Speed | -0.075 | -0.009 | [-0.025, 0.009] |
| Wave — Average Speed | 0.042 | -0.001 | [-0.020, 0.017] |
| Mirror — Peak Speed | -0.069 | -0.007 | [-0.032, 0.017] |
| Mirror — Average Speed | 0.064 | 0.007 | [-0.013, 0.028] |

*Adjusted slopes represent the change in NFL lateral speed per one-standard-deviation increase in the respective Combine metric, controlling for weight and position.*

All confidence intervals include zero, and the models explain very little variation in NFL lateral speed.

### NFL Lateral Speed vs. Pressure Allowed

In contrast to Combine performance, in-game lateral speed demonstrated a meaningful relationship with pass protection effectiveness.

| Statistic | Result |
|---|---:|
| Correlation | -0.226 |
| 95% Bootstrap CI | [-0.404, -0.037] |
| Adjusted Regression Coefficient | -0.0061 |
| P-value | 0.009 |
| Adjusted R² | 0.334 |

A one-standard-deviation increase in NFL lateral speed was associated with approximately 0.6 fewer pressures allowed per 100 pass-blocking snaps, controlling for weight and position.

### Player Examples

Three offensive linemen illustrate the differences between Combine performance and NFL movement.

| Player | Position | NFL Lateral Speed (yd/s) | Pass-Block Snaps |
|---|---|---:|---:|
| Jonah Savaiinaea | Guard | 1.181 | 571 |
| Anton Harrison | Tackle | 0.861 | 1,854 |
| Dalton Wagner | Tackle | 0.673 | 134 |

- **Jonah Savaiinaea:** Ranked near the top of the class in the mirror drill and recorded the highest NFL lateral speed in the sample.
- **Anton Harrison:** Demonstrated slightly above-average Combine performance and approximately average NFL lateral movement.
- **Dalton Wagner:** Had relatively ordinary Combine results but recorded the lowest NFL lateral speed in the sample.

## Tools & Technologies

| Tool | Application |
|---|---|
| R | Statistical computing and analysis |
| data.table | Efficient processing of large tracking datasets |
| dplyr / tidyr | Data cleaning and feature engineering |
| ggplot2 | Statistical visualization |
| Linear Regression | Evaluating relationships between movement metrics |
| Bootstrap Resampling | Estimating uncertainty and confidence intervals |
| NFL Big Data Bowl | Player-tracking data |

## Limitations & Future Work

Several limitations provide opportunities for further investigation:

- **Sample Size:** The analysis includes 88 offensive linemen who reached the NFL and recorded at least 100 pass-blocking snaps, limiting generalizability.
- **Play Context:** In-game movement is influenced by blocking assignments, protection schemes, opposing rushers, and time to throw.
- **Measurement Differences:** Combine speed measures total movement speed, while NFL speed isolates lateral movement.
- **Tracking Noise:** Position changes are measured at 10 Hz, introducing potential measurement error.

Potential extensions include:

- Measuring offensive linemen's lateral movement relative to opposing pass rushers.
- Incorporating acceleration, change-of-direction timing, and reaction time from Combine drills.
- Accounting for opposing pass-rusher quality, protection schemes, and time to throw.
- Expanding the analysis to additional draft classes.

## Conclusion

Combine lateral movement drills do not appear to capture the movement abilities that offensive linemen demonstrate during NFL pass protection.

Although the wave and mirror drills provide standardized measurements of lateral athleticism, neither meaningfully predicts in-game lateral speed. However, lateral movement during actual NFL pass protection is associated with fewer pressures allowed.

These findings suggest that evaluating offensive line movement requires more than measuring raw athleticism in scripted drills. The ability to read opposing rushers, execute footwork, and move effectively within a blocking scheme may be more important indicators of pass protection performance.

## Contributors

- Noah Saivetz
- Ben Schweitzer
- Austin Reeves
- Charles Frank

---

*Completed as part of the NFL Big Data Bowl 2027 project.*
