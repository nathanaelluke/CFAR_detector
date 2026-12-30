clc;
close all;

%% Setup
c = physconst('LightSpeed');
fc = 9.3e9; % Using carrier frequency from previous project
lambda = c/fc;
sampRate = 9699690;
mfDelay = 33; % 11-chip Barker code * 3 samples/chip

M_list = [210, 143, 323, 374, 273, 95];
PRF_list = sampRate ./ M_list;

%% Baseline unambiguous range and velocity (10 kHz PRF)
Q1_PRF = 10000;
Q1_PRI = 1/Q1_PRF;

Rmax = ((c*Q1_PRI)/2); % meters
Rmax_m = Rmax/1609.344; % Statute miles
Rmax_nm = Rmax/1852; % Nautical miles
fprintf('Maximum unambiguous range (meters): %f\n', Rmax)
fprintf('Maximum unambiguous range (nautical miles): %f\n', Rmax_nm)

Vmax = (c*Q1_PRF)/(4*fc); % m/s
Vmax_knots = Vmax * 1.943844; % knots
fprintf('Maximum unambiguous velocity (m/s): %f\n', Vmax)
fprintf('Maximum unambiguous velocity (knots): %f\n', Vmax_knots)

%% Run Simulink across all 6 PRFs
load_system('CFAR_detector');
CFAR_maps = cell(1, 6);

for k = 1:6
    M = M_list(k);
    PRF = PRF_list(k);
    PRI = 1/PRF;

    [X, Y] = meshgrid(4:M-3, 4:61);
    Z = [reshape(X, 1, 58*(M-6)); reshape(Y, 1, 58*(M-6))];

    assignin('base', 'M', M);
    assignin('base', 'Z', Z);
    assignin('base', 'PRF', PRF);

    % Run past two 64-pulse CPIs so the final frame is full
    out = sim('CFAR_detector', 'StopTime', num2str(135*PRI));

    rawCFAR = out.CFAR(:,:,end);
    RD_pwr = abs(out.rangeDoppler(4:M-3, 4:61, end)).^2;

    % Keep only local range peaks (within +/-1 pulse length) to drop Barker sidelobes
    peakCFAR = false(size(rawCFAR));
    [rIdx, dIdx] = find(rawCFAR == 1);
    for j = 1:numel(rIdx)
        r0 = rIdx(j);
        d0 = dIdx(j);
        rWin = max(1, r0 - mfDelay) : min(size(rawCFAR, 1), r0 + mfDelay);
        inWin = rWin(rawCFAR(rWin, d0) == 1);
        if RD_pwr(r0, d0) >= max(RD_pwr(inWin, d0))
            peakCFAR(r0, d0) = true;
        end
    end

    CFAR_maps{k} = double(peakCFAR);

    if k == 1
        out_prf1 = out;
        CFAR_raw_prf1 = rawCFAR;
        M_prf1 = M;
        PRI_prf1 = PRI;
    end
end

CFAR1 = CFAR_maps{1};
CFAR2 = CFAR_maps{2};
CFAR3 = CFAR_maps{3};
CFAR4 = CFAR_maps{4};
CFAR5 = CFAR_maps{5};
CFAR6 = CFAR_maps{6};

%% Multi-PRF target resolution
[targets, unfolded] = CFAR_Detector(CFAR1, CFAR2, CFAR3, CFAR4, CFAR5, CFAR6);

fprintf('\nResolved targets (%d found):\n', size(targets, 1));
for i = 1:size(targets, 1)
    fprintf('Target %d: %.2f m/s, %.2f m out\n', i, targets(i,1), targets(i,2));
end

%% Unfolded detections plot
figure;
hold on;
colors = lines(6);
for k = 1:6
    pts = unfolded.X(unfolded.labels == k, :);
    scatter(pts(:,1), pts(:,2), 20, colors(k,:), 'filled', ...
        'MarkerFaceAlpha', 0.65, 'DisplayName', sprintf('PRF %d', k));
end
if ~isempty(targets)
    scatter(targets(:,1), targets(:,2), 160, 'k', 'x', 'LineWidth', 2.4, ...
        'DisplayName', 'Resolved target');
end
scatter(500, 10000, 140, 'r', 'o', 'LineWidth', 2.0, 'DisplayName', 'True target');
xlabel('Velocity (m/s)');
ylabel('Range (m)');
title('Multi-PRF Unfolded Detections and Resolved Target');
legend('Location', 'bestoutside');
box on;
grid on;
hold off;

%% Fast-time slow-time (PRF 1)
figure;
CPI = out_prf1.fastTslowT(:,:,end);
imagesc(abs(CPI));
title('Fast-Time vs Slow-Time Matrix (Magnitude)');
xlabel('Slow Time Samples');
ylabel('Fast Time Samples');

%% 3D fast-time / slow-time (PRF 1)
figure;
[NR, NC] = size(CPI);
rng = (0:NR-1) * c / (2*sampRate);
slow = (0:NC-1) * PRI_prf1;
surf(slow, rng, abs(CPI), 'EdgeColor', 'none');
xlabel('Slow Time (s)'); ylabel('Range (m)'); zlabel('|CPI|');
title('Fast-Time / Slow-Time (3D)');
view(45, 30); shading interp;

%% Range-doppler (PRF 1)
figure;
FFT_CPI = out_prf1.rangeDoppler(:,:,end);
imagesc(abs(FFT_CPI));
title('Range-Doppler Map');
xlabel('Doppler Bins');
ylabel('Range Bins');

%% Output detections (PRF 1)
figure;
imagesc(4:61, 4:(M_prf1-3), CFAR_raw_prf1); % x = Doppler bins, y = Range samples
set(gca, 'YDir', 'reverse'); % make range increase top -> bottom
xlabel('Doppler bin index');
ylabel('Range sample index');
title('CFAR detections (1 = detection)');
colormap(gray(2));
colorbar('Ticks', [0,1], 'TickLabels', {'no detect','detect'});
yt = 20:20:(M_prf1-3);
set(gca, 'YTick', yt, 'YTickLabel', yt);
