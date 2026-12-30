# Pulse-Doppler Radar and 2-D CA-CFAR Detector

This was a radar signal processing project I built in MATLAB and Simulink R2025a for my Introduction to Radar Systems class (EGEE 4710), using the Phased Array System Toolbox, DSP System Toolbox, and Statistics and Machine Learning Toolbox. The goal was to simulate a head-on closing engagement between two aircraft, run the return through pulse compression, Doppler FFT, and a 2-D CA-CFAR detector, and resolve the range and velocity ambiguities across six PRFs.

## Original Implementation

The radar runs at 9.3 GHz with a sample rate of 9,699,690 Hz, a 16x16 transmit/receive array, and an 11-chip Barker phase-coded waveform at 3 samples per chip. My aircraft starts at `[0, 0, 3000]` m moving at 250 m/s and the target starts at `[10000, 0, 3000]` m moving at -250 m/s, giving a 500 m/s closing speed at 10,000 m.

In [CFAR_detector.slx](CFAR_detector.slx), the return passes through a matched filter using the Barker coefficients and buffers into 64 pulses to build the fast-time / slow-time matrix. A 64-point FFT and `fftshift` along slow time produce the Range-Doppler map, and its magnitude squared feeds Simulink's 2-D CA-CFAR block.

![Simulink radar model](media/images/simulink_model.png)

At a 10,000 Hz baseline PRF and 9.3 GHz carrier:

- Maximum unambiguous range: 14,989.6 m (8.1 nmi), so 10,000 m is unambiguous.
- Maximum unambiguous velocity: 80.59 m/s (156.7 knots), so 500 m/s is well past the Doppler limit.

Adding pulse compression and the matched filter sharpened the Range-Doppler map a lot. Without it, the return smeared across roughly 100 samples in range. With the matched filter, the main peak shrank to about 3 samples wide.

| Without Pulse Compression | With Pulse Compression |
| --- | --- |
| ![Range-Doppler map without pulse compression](media/images/range_doppler_uncompressed.png) | ![Range-Doppler map with pulse compression](media/images/range_doppler_compressed.png) |
| ![Zoomed pulse width without compression](media/images/pulse_width_uncompressed.png) | ![Zoomed pulse width with compression](media/images/pulse_width_compressed.png) |

To resolve the Doppler ambiguity, [CFAR_detector_script.m](CFAR_detector_script.m) runs the model across six staggered PRFs, 9,699,690 Hz divided by 210, 143, 323, 374, 273, and 95 samples per PRI. [CFAR_Detector.m](CFAR_Detector.m) unfolds each PRF's detections and clusters the overlaps with `dbscan`.

![3D fast-time slow-time matrix](media/images/fast_slow_time_3d.png)

My class submission only partially worked. It reported five targets instead of one, and the closest match was 10,260.81 m and 410.74 m/s, almost 90 m/s off in closing speed. The PRF 1 CFAR map smeared detections down the whole column, and the unfolded plot came out covered in horizontal bands with four false targets.

| Original CFAR Output (PRF 1) | Original 6-PRF Detections |
| --- | --- |
| ![Original 2-D CFAR detection matrix](media/images/cfar_detections_original.png) | ![Original multi-PRF unfolded detections and reported targets](media/images/resolved_targets_original.png) |

## Bugs and Fixes

When I first built this for class, I lost a lot of time to a chip width that was too wide for the highest PRF, picking PRFs that weren't relatively prime, and shifting zero Doppler too far left. Going back through the code later, I found several bugs that explained the speed error and false targets:

- Simulink already outputs `out.CFAR` as an `(M-6) x 58` range-by-Doppler matrix. Calling `reshape(CFAR, 58, M-6)` scrambled it, stretching the PRF 1 return down the column and creating the horizontal bands in the unfolded plot.
- I used the cropped CFAR dimensions `M-6` and `58` to compute range and Doppler bin spacing instead of the full PRI length `M` and 64-point FFT. I also didn't add back the 3-cell CFAR border at `4:M-3` and `4:61`, or subtract the 33-sample delay from the matched filter.
- `Vmax = c * PRF / (4 * fc)` is only half the Doppler span, which runs from `-Vmax` to `+Vmax`. Dividing `Vmax` instead of `2 * Vmax` across the Doppler bins cut the velocity spacing in half, and PRF 3 was missing a `/2` on `Xoffset3`.
- Hardcoding `rety = 4` range copies stopped the highest PRFs short of 10,000 m: `M = 143` stopped at 8.8 km and `M = 95` stopped at 5.9 km, which is why the light-blue PRF 6 points cut off below 6 km. Computing the copy counts from a 0 to 20 km and -750 to 750 m/s search window fixed that.
- I normalized `[velocity, range]` with `zscore` before `dbscan`, so my `eps = 0.00444` threshold depended on whatever false detections happened to be in the array instead of physical bin sizes. I also only required 2 of 6 PRFs to agree, and `mean(pointsInCluster(1,:), 1)` only averaged the first point in each cluster. Scaling by 20 m/s and 25 m tolerances, requiring at least 4 of 6 PRFs, and keeping only local range peaks per Doppler bin dropped the Barker sidelobes and got rid of the false targets.
- In [CFAR_detector.slx](CFAR_detector.slx), `ChipWidth` was saved at `1/969969`, giving a 110-sample pulse longer than PRF 6's 95-sample PRI, and `Free Space1` and `Radar Target` were still set to 10 GHz with `MaximumDistance` at `10e3`. Changing those to `3/9699690`, 9.3 GHz, and `40e3`, and pointing both waveform blocks at the `PRF` workspace variable, let the script sweep all six PRFs in a loop.

## Results

Dropping the extra `reshape` puts the PRF 1 target return near range bin 50 and Doppler bin 12, with Barker sidelobes above and below it. Across all six PRFs, four of them line up on a single target at 500.57 m/s and 9,998.55 m with no false targets.

| Fixed CFAR Output (PRF 1) | Fixed 6-PRF Detections |
| --- | --- |
| ![Fixed 2-D CFAR detection matrix for PRF 1](media/images/cfar_detections.png) | ![Fixed multi-PRF unfolded detections and resolved target](media/images/resolved_targets.png) |

Against the simulated target starting at 10,000 m and 500 m/s:

| Version | Best Match | Error (Speed / Range) | False Targets |
| --- | --- | --- | ---: |
| Original submission | 410.74 m/s, 10,260.81 m | -17.9% / +2.6% | 4 |
| Fixed version | 500.57 m/s, 9,998.55 m | +0.11% / -0.015% | 0 |

At 500 m/s, the target closes by 1 to 2 m over the 64-pulse CPI, so 9,998.55 m lands right on the range bin.

Two of the six PRFs still missed the target. On PRF 2, where `M = 143`, it landed at Doppler bin 62, outside the `4:61` CFAR window. On PRF 3, where `M = 323`, the echo arrived during the next transmit pulse (`647 mod 323 = 1`), so the T/R switch blanked most of it out. Having six PRFs meant the other four still caught it.

## Running the Project

Run [CFAR_detector_script.m](CFAR_detector_script.m) to simulate all six PRFs, resolve the target, and generate the plots.
