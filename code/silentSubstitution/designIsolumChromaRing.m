function settingsHighMatrix = designIsolumChromaRing(modResult, n, varargin)
% Design maximally chromatic, isoluminant settings at n evenly spaced xy angles
%
% Syntax:
%   settingsHighMatrix = designIsoluminantChromaticRing(modResult, n)
%
% Description:
%   Takes an existing modResult struct, calculates the photopic luminance of
%   its background spectrum, and finds primary settings that match this
%   luminance while maximizing distance from the center of the CIE 1931 xy
%   chromaticity diagram at n evenly spaced angular positions. Generates a
%   figure showing the background and all high spectra on the xy diagram.
%
% Inputs:
%   modResult             - Struct. A modResult struct returned by
%                           designModulation.
%   n                     - Positive integer. Number of evenly spaced
%                           angular positions around 360 degrees.
%
% Optional key/value pairs:
%   'xyCenter'            - 1x2 vector. The [x, y] origin from which
%                           distance is maximized. Defaults to [1/3, 1/3].
%   'startAngleDeg'       - Scalar. Starting angle in degrees. Default 0.
%   'primaryHeadRoom'     - Scalar or 1xnPrimaries vector. Headroom from
%                           the [0, 1] primary limits. If empty, inherits
%                           from modResult.meta.p.primaryHeadRoom (or 0).
%   'visible'             - Char. Figure visibility ('on' or 'off').
%                           Default 'on'.
%   'verbose'             - Logical. Display optimization info. Default false.
%
% Outputs:
%   settingsHighMatrix    - nPrimaries x n matrix. Each column contains the
%                           primary settings for one angular position.
%
% Examples:
%{
    settingsHighMatrix = designIsoluminantChromaticRing(modResult, 12);
%}

%% Parse inputs
p = inputParser;
p.addRequired('modResult', @isstruct);
p.addRequired('n', @(x) isnumeric(x) && isscalar(x) && x >= 1 && mod(x,1) == 0);
p.addParameter('xyCenter', [1/3, 1/3], @(x) isnumeric(x) && numel(x) == 2);
p.addParameter('startAngleDeg', 0, @(x) isnumeric(x) && isscalar(x));
p.addParameter('primaryHeadRoom', [], @isnumeric);
p.addParameter('visible', 'on', @ischar);
p.addParameter('verbose', false, @islogical);
p.parse(modResult, n, varargin{:});

xyCenter = p.Results.xyCenter(:)';
startAngleDeg = p.Results.startAngleDeg;
primaryHeadRoom = p.Results.primaryHeadRoom;
visible = p.Results.visible;
verbose = p.Results.verbose;

%% Extract device & background properties from modResult
B_primary = modResult.meta.B_primary;
wavelengthsNm = modResult.wavelengthsNm;
backgroundSPD = modResult.backgroundSPD;
settingsBackground = modResult.settingsBackground;
nPrimaries = size(B_primary, 2);

% Resolve primary headroom
if isempty(primaryHeadRoom)
    if isfield(modResult.meta, 'p') && isfield(modResult.meta.p, 'primaryHeadRoom')
        primaryHeadRoom = modResult.meta.p.primaryHeadRoom;
    else
        primaryHeadRoom = 0;
    end
end
if isscalar(primaryHeadRoom)
    primaryHeadRoom = repmat(primaryHeadRoom, 1, nPrimaries);
else
    assert(length(primaryHeadRoom) == nPrimaries, ...
        'primaryHeadRoom must be scalar or match number of primaries.');
end

lb = zeros(nPrimaries, 1) + primaryHeadRoom(:);
ub = ones(nPrimaries, 1) - primaryHeadRoom(:);

%% Calculate background luminance and chromaticity (as in plotModResult)
load('T_xyz1931.mat', 'T_xyz1931', 'S_xyz1931');
S = WlsToS(wavelengthsNm);
T_xyz = SplineCmf(S_xyz1931, 683 * T_xyz1931, S);

M_xyz = T_xyz * B_primary;
M_sum = sum(M_xyz, 1);

bg_photopicLuminanceCdM2_Y = T_xyz(2, :) * backgroundSPD;
bg_chromaticity_xy = (T_xyz(1:2, :) * backgroundSPD) / sum(T_xyz * backgroundSPD);

%% Set up solver options
V = ver;
hasOptimToolbox = any(strcmp({V.Name}, 'Optimization Toolbox'));

if hasOptimToolbox
    if verbose
        linprogOpts = optimoptions('linprog', 'Display', 'final');
    else
        linprogOpts = optimoptions('linprog', 'Display', 'none');
    end
else
    optionsBADS.OptimToolbox = 0;
    if verbose
        optionsBADS.Display = 'iter';
    else
        optionsBADS.Display = 'off';
    end
    lumWeight = 1e4;
    dirWeight = 1e4;
end

%% Solve for each of the n evenly spaced angles
anglesDeg = mod(startAngleDeg + (0:n-1) * (360 / n), 360);
settingsHighMatrix = nan(nPrimaries, n);
high_chromaticity_xy = nan(2, n);

x0 = xyCenter(1);
y0 = xyCenter(2);

for ii = 1:n
    theta = deg2rad(anglesDeg(ii));
    c = cos(theta);
    s = sin(theta);

    % Isoluminance and ray-direction equality constraints
    Aeq = [M_xyz(2, :); ...
          -s * (M_xyz(1, :) - x0 * M_sum) + c * (M_xyz(2, :) - y0 * M_sum)];
    beq = [bg_photopicLuminanceCdM2_Y; 0];

    % Forward-ray inequality constraint (r >= 0)
    A_ineq = -(c * (M_xyz(1, :) - x0 * M_sum) + s * (M_xyz(2, :) - y0 * M_sum));
    b_ineq = 0;

    % Linear objective to maximize distance along ray
    if abs(s) > 1e-9
        f = sign(s) * M_sum';
    else
        f = -sign(c) * M_xyz(1, :)';
    end

    if hasOptimToolbox
        [settingsHigh, ~, exitflag] = linprog(f, A_ineq, b_ineq, Aeq, beq, lb, ub, linprogOpts);
        if exitflag <= 0 || isempty(settingsHigh)
            warning('designIsoluminantChromaticRing:Infeasible', ...
                'No feasible isoluminant solution found at angle %.1f deg.', anglesDeg(ii));
            continue
        end
    else
        badsObj = @(pRow) badsChromaObjective(pRow', M_xyz, bg_photopicLuminanceCdM2_Y, xyCenter, c, s, lumWeight, dirWeight);
        settingsHigh = bads(badsObj, settingsBackground', lb', ub', lb', ub', [], optionsBADS)';
    end

    settingsHighMatrix(:, ii) = settingsHigh;
    highSPD = B_primary * settingsHigh;
    high_chromaticity_xy(:, ii) = (T_xyz(1:2, :) * highSPD) / sum(T_xyz * highSPD);
end

%% Plot background and high spectra on the CIE xy chromaticity diagram
figure('Visible', visible, 'Name', sprintf('Isoluminant Chromatic Ring (n = %d)', n));
plotChromaticity;
hold on

% Plot the high spectra loci
plot(high_chromaticity_xy(1, :), high_chromaticity_xy(2, :), 'o', ...
    'MarkerEdgeColor', 'w', 'MarkerFaceColor', 'k', 'LineWidth', 1.5, 'MarkerSize', 8);

% Plot the background locus
plot(bg_chromaticity_xy(1), bg_chromaticity_xy(2), 'o', ...
    'MarkerEdgeColor', 'w', 'MarkerFaceColor', [0.5 0.5 0.5], 'LineWidth', 2, 'MarkerSize', 10);

% Add text to give the background xy chromaticity values
text(bg_chromaticity_xy(1), bg_chromaticity_xy(2) + 0.05, ...
    sprintf('[%2.2f, %2.2f]', bg_chromaticity_xy(1:2)), ...
    'HorizontalAlignment', 'center');

% Labels
xlabel('x chromaticity');
ylabel('y chromaticity');
title(sprintf('Luminance %2.1f cd/m^2 (n = %d)', bg_photopicLuminanceCdM2_Y, n));
axis square

end

%% LOCAL FUNCTIONS
function val = badsChromaObjective(pCol, M_xyz, Y_bg, xyCenter, c, s, lumWeight, dirWeight)
    XYZ = M_xyz * pCol;
    sumXYZ = sum(XYZ);
    if sumXYZ <= 0
        val = 1e9;
        return;
    end
    xy = XYZ(1:2) / sumXYZ;
    dxy = xy - xyCenter(:);

    r = dxy(1) * c + dxy(2) * s;
    perpErr = -dxy(1) * s + dxy(2) * c;
    lumErr = (XYZ(2) - Y_bg) / max(Y_bg, 1e-9);

    val = -r + lumWeight * (lumErr^2) + dirWeight * (perpErr^2);
end