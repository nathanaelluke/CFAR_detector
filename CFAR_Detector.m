function [targets, unfolded] = CFAR_Detector(DetectionMap1, DetectionMap2, ...
    DetectionMap3, DetectionMap4, DetectionMap5, DetectionMap6)

c = physconst('LightSpeed');
fc = 9.3e9; % Using carrier frequency from previous project
sampRate = 9699690;
N_dopp = 64;
cfarBorder = 3; % 1 guard + 2 training cells
mfDelay = 33;   % 11-chip Barker code * 3 samples/chip

M_list = [210, 143, 323, 374, 273, 95];
PRF_list = sampRate ./ M_list;
maps = {DetectionMap1, DetectionMap2, DetectionMap3, ...
        DetectionMap4, DetectionMap5, DetectionMap6};

R_search_max = 20000; % meters
V_search_max = 750;   % m/s
RangeRes = c / (2 * sampRate);

Detections = cell(1, 6);
for k = 1:6
    M = M_list(k);
    PRF = PRF_list(k);
    PRI = 1 / PRF;

    Rmax = (c * PRI) / 2;         % meters
    Vspan = (c * PRF) / (2 * fc); % full -Vmax to +Vmax span (m/s)
    DoppRes = Vspan / N_dopp;

    [rows, cols] = find(maps{k} == 1);
    pts = [];
    for idx = 1:numel(rows)
        r_bin = rows(idx) + cfarBorder;
        d_bin = cols(idx) + cfarBorder;

        r_sample = mod(r_bin - mfDelay, M);
        r_base = r_sample * RangeRes;
        v_base = (d_bin - (N_dopp/2 + 1)) * DoppRes; % fftshift puts DC at bin 33

        kr_vals = 0 : floor((R_search_max - r_base) / Rmax);
        kv_vals = ceil((-V_search_max - v_base) / Vspan) : ...
                  floor((V_search_max - v_base) / Vspan);

        [KV, KR] = meshgrid(kv_vals, kr_vals);
        v_cand = v_base + KV(:) * Vspan;
        r_cand = r_base + KR(:) * Rmax;
        pts = [pts; v_cand, r_cand];
    end
    Detections{k} = pts;
end

sizes = cellfun(@(a) size(a, 1), Detections);
X = vertcat(Detections{:});
labels = repelem((1:6)', sizes);

unfolded.X = X;
unfolded.labels = labels;

if isempty(X)
    targets = [];
    return;
end

vTol = 20; % m/s
rTol = 25; % meters
X_scaled = [X(:, 1) / vTol, X(:, 2) / rTol];

[clusterIdx, ~] = dbscan(X_scaled, 1.0, 4);

clusterIDs = unique(clusterIdx);
clusterIDs = clusterIDs(clusterIDs > 0);

minPRFs = 4;
targets = [];
for i = 1:numel(clusterIDs)
    members = (clusterIdx == clusterIDs(i));
    if numel(unique(labels(members))) >= minPRFs
        pointsInCluster = X(members, :);
        targets(end+1, :) = mean(pointsInCluster, 1);
    end
end

end
