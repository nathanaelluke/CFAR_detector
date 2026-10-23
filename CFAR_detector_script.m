clc;
close all;
%% Constants
c = physconst('LightSpeed');
fc = 9.3e9; % Using carrier frequency from previous project
lambda = c/fc;
sampRate = 9699690;

%% Question 1

PRF = [9699.69, 10010, 746130, 881790, 1385670, 1939938]; %Hz
PRI = 1/PRF(1);

% a
Rmax = ((c*PRI)/2); % meters
Rmax_m = Rmax/1609.344; % Statute miles
Rmax_nm = Rmax/1852; % Nautical miles
fprintf('Maximum unambiguous range (meters): %f\n', Rmax)
fprintf('Maximum unambiguous range (nautical miles): %f\n', Rmax_nm)

% b
Vmax = (c*PRF(1))/(4*fc); % m/s
Vmax_knots = Vmax * 1.943844; % knots
fprintf('Maximum unambiguous velocity (m/s): %f\n', Vmax)
fprintf('Maximum unambiguous velocity (knots): %f\n', Vmax_knots)

%% Fast-time slow-time
figure
CPI = out.fastTslowT(:,:,2);
imagesc(abs(CPI))
title('Fast-Time vs Slow-Time Matrix (Magnitude)')
xlabel('Slow Time Samples')
ylabel('Fast Time Samples')

figure
imagesc(real(CPI))
title('Fast-Time vs Slow-Time Matrix (Real Part)')
xlabel('Slow Time Samples')
ylabel('Fast Time Samples')

%% 3D fast-time / slow-time
[NR, NC] = size(CPI);
rng = (0:NR-1) * c / (2*sampRate);
slow = (0:NC-1) * PRI;
surf(slow, rng, abs(CPI), 'EdgeColor','none');
xlabel('Slow Time'); ylabel('Range (m)'); zlabel('|CPI|');
title('Fast-Time / Slow-Time (3D)');
view(45,30); shading interp

%% Range-doppler
figure
FFT_CPI = out.rangeDoppler(:,:,2);
imagesc(abs(FFT_CPI))
title('Range-Doppler Map')
xlabel('Doppler Bins')
ylabel('Range Bins')

%% CFAR
M = ceil(sampRate * PRI);
[X, Y] = meshgrid(4:M-3, 4:61);
X = reshape(X, 1, 58*(M-6));
Y = reshape(Y, 1, 58*(M-6));
Z = [X; Y];

CFAR = out.CFAR;

CFAR = CFAR(:,:,2);

R = reshape(CFAR, 58, M-6);
R = R.';

figure;
imagesc(4: (M-3), 4:61, R.');  
axis xy;                       
xlabel('Range sample index');
ylabel('Doppler bin index');
title('CFAR detections (1 = detection)');
colormap(gray(2));
colorbar('Ticks',[0,1],'TickLabels',{'no detect','detect'});

