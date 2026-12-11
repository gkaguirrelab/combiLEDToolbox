function contrastScale = calcContrastAttenuation(obj,frequencies)
% Calculate expected sinusoidal contrast attenuation from LED update timing
%
% Syntax:
%   contrastScale = obj.calcContrastAttenuation(frequencies)
%
% Description:
%   Uses the stored timePerLEDUpdateMicroSecs and the number of active LEDs
%   (determined from settingsHigh and settingsLow) to compute the
%   zero-order hold contrast attenuation for sinusoidal modulations.
%
% Inputs:
%   frequencies           - Vector of sinusoidal modulation frequencies [Hz].
%
% Outputs:
%   contrastScale         - Contrast scaling factors (0 to 1), same size
%                           as frequencies.

% Ensure we have a measured update time
if isempty(obj.timePerLEDUpdateMicroSecs)
    if ~isempty(obj.serialObj)
        obj.getTimePerLEDUpdate();
    end
    if isempty(obj.timePerLEDUpdateMicroSecs)
        error('CombiLEDcontrol:MissingUpdateTime', ...
            'timePerLEDUpdateMicroSecs is empty. Run getTimePerLEDUpdate first.');
    end
end

% Identify the number of active (modulating) LEDs
nActiveLEDs = sum(obj.settingsHigh ~= obj.settingsLow);

% If no LEDs are modulating, return unity scaling
if nActiveLEDs == 0
    contrastScale = ones(size(frequencies));
    return
end

% Effective per-LED hold period in seconds
discreteT = nActiveLEDs * (obj.timePerLEDUpdateMicroSecs * 1e-6);

% Zero-order hold magnitude response: |sinc(f * discreteT)|
x = pi * frequencies * discreteT;
contrastScale = ones(size(frequencies));
nz = x ~= 0;
contrastScale(nz) = abs(sin(x(nz)) ./ x(nz));

end