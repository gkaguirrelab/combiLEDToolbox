function results = measureCombiLEDThresholds(obj, varargin)
% Interactive binary-search utility to measure per-LED hardware turn-on and
% turn-off hysteresis thresholds for a CombiLEDcontrol object.
%
% Usage:
%   results = measureCombiLEDThresholds(combiObj)
%   results = measureCombiLEDThresholds(combiObj, 'primaries', 1:8, 'settleSecs', 0.15)
%   results = measureCombiLEDThresholds(combiObj, 'playBeep', false)
%
% Key controls (with the prompt figure focused):
%   y / 1 / RightArrow : Light is VISIBLE (ON)
%   n / 0 / LeftArrow  : Light is DARK (OFF)
%   r                  : Repeat the current trial (re-triggers dark/ignite reset)
%   q / Escape         : Abort cleanly and turn all LEDs off

p = inputParser;
p.addParameter('primaries', 1:obj.nPrimaries, @(x) isnumeric(x) && all(x >= 1 & x <= obj.nPrimaries));
p.addParameter('initMaxVal', 0.05, @(x) isnumeric(x) && x > 0 && x <= 1);
p.addParameter('settleSecs', 0.15, @(x) isnumeric(x) && x >= 0);
p.addParameter('playBeep', true, @islogical);
p.parse(varargin{:});

primaries  = p.Results.primaries;
initMaxVal = p.Results.initMaxVal;
settleSecs = p.Results.settleSecs;
playBeep   = p.Results.playBeep;

settingScale = 65535;
dacStep      = 1 / 4095;  % Stop binary search at 1-DAC-step resolution

% Precompute a short, click-free 60 ms cue tone (800 Hz)
fs       = 8192;
tTone    = (0:round(0.06 * fs) - 1) / fs;
cueTone  = 0.25 * sin(2 * pi * 800 * tTone);
nRamp    = round(0.005 * fs);
ramp     = 0.5 * (1 - cos(pi * (0:nRamp - 1) / nRamp));
cueTone(1:nRamp)           = cueTone(1:nRamp) .* ramp;
cueTone(end - nRamp + 1:end) = cueTone(end - nRamp + 1:end) .* fliplr(ramp);

% Prepare output arrays
onFloat  = nan(1, obj.nPrimaries);
offFloat = nan(1, obj.nPrimaries);
onU16    = zeros(1, obj.nPrimaries, 'uint16');
offU16   = zeros(1, obj.nPrimaries, 'uint16');

% Disable on-board gamma correction so we measure raw driver thresholds
obj.setDirectModeGamma(false);
obj.goDark();

% Create a minimal, dark-themed figure to capture single-key responses
fig = figure('Name', 'CombiLED Threshold Measurement', ...
    'NumberTitle', 'off', 'MenuBar', 'none', 'ToolBar', 'none', ...
    'Color', [0.08 0.08 0.08], 'Position', [200 200 520 220], ...
    'KeyPressFcn', @onKeyPress);
txt = uicontrol(fig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.05 0.1 0.9 0.8], 'BackgroundColor', [0.08 0.08 0.08], ...
    'ForegroundColor', [0.85 0.85 0.85], 'FontSize', 12, ...
    'HorizontalAlignment', 'left', 'String', 'Initializing...');

% Guarantee clean shutdown on normal exit, abort, or error
cleanupObj = onCleanup(@() cleanupSession(obj, fig));

aborted = false;

for idx = 1:numel(primaries)
    led = primaries(idx);

    % =====================================================================
    % 1. MEASURE TURN-ON THRESHOLD (rising from complete darkness)
    % =====================================================================
    lo = 0.0;
    hi = initMaxVal;

    % Ensure the upper bracket actually turns the LED on
    while hi <= 1.0
        resp = runTrial(led, hi, 'on', 0);
        if strcmp(resp, 'quit'), aborted = true; break; end
        if strcmp(resp, 'on'), break; end
        lo = hi;
        hi = min(1.0, hi * 2.0);
        if lo >= 1.0
            warning('LED %d did not illuminate even at 1.0.', led);
            break;
        end
    end
    if aborted, break; end

    % Binary search for the lowest setting that turns the LED ON from dark
    while (hi - lo) > dacStep
        mid = 0.5 * (lo + hi);
        resp = runTrial(led, mid, 'on', 0);
        if strcmp(resp, 'quit'), aborted = true; break; end
        if strcmp(resp, 'on')
            hi = mid;   % mid turned it ON -> threshold is <= mid
        else
            lo = mid;   % mid stayed OFF -> threshold is > mid
        end
    end
    if aborted, break; end

    onFloat(led) = hi;
    onU16(led)   = uint16(round(hi * settingScale));

    % =====================================================================
    % 2. MEASURE TURN-OFF THRESHOLD (falling from illuminated state)
    % =====================================================================
    igniteVal = min(1.0, max(onFloat(led) * 1.5, initMaxVal));
    lo = 0.0;
    hi = onFloat(led);  % Turn-off is always <= turn-on

    % Binary search for the highest setting that turns the LED OFF from light
    while (hi - lo) > dacStep
        mid = 0.5 * (lo + hi);
        resp = runTrial(led, mid, 'off', igniteVal);
        if strcmp(resp, 'quit'), aborted = true; break; end
        if strcmp(resp, 'on')
            hi = mid;   % still ON -> turn-off threshold is < mid
        else
            lo = mid;   % turned OFF -> turn-off threshold is >= mid
        end
    end
    if aborted, break; end

    offFloat(led) = lo;
    offU16(led)   = uint16(round(lo * settingScale));

    fprintf('LED %d (0-indexed %d): ON = %.5f (%5d) | OFF = %.5f (%5d)\n', ...
        led, led - 1, onFloat(led), onU16(led), offFloat(led), offU16(led));
end

obj.goDark();

% Package results
results.primaries = primaries;
results.onFloat   = onFloat;
results.offFloat  = offFloat;
results.onU16     = onU16;
results.offU16    = offU16;
results.aborted   = aborted;

% Print copy-pasteable firmware declarations
if ~aborted
    fprintf('\n--- Copy into combiLEDFirmware.ino ---\n');
    fprintf('const uint16_t ledOnThresh[nLEDs]  = { %s };\n', strjoin(string(onU16), ', '));
    fprintf('const uint16_t ledOffThresh[nLEDs] = { %s };\n', strjoin(string(offU16), ', '));
    fprintf('--------------------------------------\n');
end

    % ---------------------------------------------------------------------
    % Nested helper: present one trial with proper hysteresis reset
    % ---------------------------------------------------------------------
    function resp = runTrial(ledIdx, testVal, modeStr, igniteLevel)
        while true
            % 1. Apply the required starting state
            if strcmp(modeStr, 'on')
                obj.goDark();
            else
                sIgnite = zeros(1, obj.nPrimaries);
                sIgnite(ledIdx) = igniteLevel;
                obj.setPrimaries(sIgnite);
            end
            pause(settleSecs);

            % 2. Apply the test setting
            sTest = zeros(1, obj.nPrimaries);
            sTest(ledIdx) = testVal;
            obj.setPrimaries(sTest);

            % 3. Update prompt and issue audio cue for observer response
            if isvalid(fig)
                set(txt, 'String', sprintf( ...
                    ['LED %d of %d  —  Measuring TURN-%s\n\n' ...
                     'Test setting : %.5f  (uint16: %d)\n\n' ...
                     '  [y / 1 / Right]  Visible (ON)\n' ...
                     '  [n / 0 / Left]   Dark (OFF)\n' ...
                     '  [r]              Repeat trial\n' ...
                     '  [q / Esc]        Quit'], ...
                    ledIdx, obj.nPrimaries, upper(modeStr), testVal, round(testVal * settingScale)));
                drawnow;
            end

            if playBeep
                try
                    sound(cueTone, fs);
                catch
                    beep;
                end
            end

            resp = waitForValidKey();
            if ~strcmp(resp, 'repeat')
                return;
            end
        end
    end

    % ---------------------------------------------------------------------
    % Nested helpers: key handling
    % ---------------------------------------------------------------------
    function onKeyPress(src, evt)
        setappdata(src, 'lastKey', evt.Key);
        uiresume(src);
    end

    function resp = waitForValidKey()
        while true
            if ~isvalid(fig)
                resp = 'quit';
                return;
            end
            setappdata(fig, 'lastKey', '');
            uiwait(fig);
            if ~isvalid(fig)
                resp = 'quit';
                return;
            end
            k = getappdata(fig, 'lastKey');
            switch k
                case {'y', '1', 'rightarrow'}
                    resp = 'on';     return;
                case {'n', '0', 'leftarrow'}
                    resp = 'off';    return;
                case 'r'
                    resp = 'repeat'; return;
                case {'q', 'escape'}
                    resp = 'quit';   return;
            end
        end
    end
end

function cleanupSession(obj, fig)
    try obj.goDark(); catch, end
    if isvalid(fig)
        close(fig);
    end
end