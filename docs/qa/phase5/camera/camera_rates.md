# Camera / FOV: largest rate of change per situation

Measured on the recorded run (practice mode, Citadel, 960x540, fixed 30 fps). FOV rate in degrees per second,
eye rate in metres per second, largest value between two consecutive frames inside the window.

| Situation | before: FOV range (deg) | after: FOV range (deg) | before: max FOV rate (deg/s) | after: max FOV rate (deg/s) | before: max eye rate (m/s) | after: max eye rate (m/s) |
|---|---|---|---|---|---|---|
| walk to sprint | 86.13 .. 90.50 | 86.13 .. 90.50 | 18.3 | 18.3 | 0.00 | 0.00 |
| sprint to walk | 86.02 .. 90.00 | 86.02 .. 90.00 | 13.2 | 13.2 | 0.00 | 0.00 |
| jump and landing | 86.00 .. 86.02 | 86.00 .. 86.02 | 0.1 | 0.1 | 0.60 | 0.60 |
| slide in and out | 86.20 .. 88.89 | 86.20 .. 88.89 | 11.7 | 11.7 | 4.95 | 3.60 |
| aim down sights (in) | 68.00 .. 86.00 | 68.00 .. 86.00 | 147.5 | 147.5 | 0.00 | 0.00 |
| aim down sights (out) | 68.00 .. 88.61 | 68.00 .. 88.61 | 147.5 | 147.5 | 0.00 | 0.00 |
| sprinting jump | 86.34 .. 90.42 | 90.49 .. 90.50 | 19.1 | 0.0 | 0.60 | 0.60 |
| dying while sprinting | 86.00 .. 90.50 | 86.03 .. 90.50 | 134.9 | 14.9 | 0.00 | 0.03 |
| respawn | 86.00 .. 86.00 | 86.00 .. 89.99 | 0.0 | 13.9 | 0.00 | 0.24 |
