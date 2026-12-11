function timePerLEDUpdateMicroSecs = calcTimePerLEDUpdate(obj)
% Empirically measure and store the LED update time in microseconds
%
% Syntax:
%   timePerLEDUpdateMicroSecs = obj.calcTimePerLEDUpdate()
%
% Description:
%   Queries the CombiLED in CONFIG mode using the 'UT' command, which
%   measures the wall-clock time per LED update without altering light
%   output. The result is stored in obj.timePerLEDUpdateMicroSecs.
%
% Outputs:
%   timePerLEDUpdateMicroSecs - Scalar. Measured update time per LED [us].

timePerLEDUpdateMicroSecs = [];

% Check that we have an open connection
if isempty(obj.serialObj)
    warning('Serial connection not yet established');
    return
end

% Place the CombiLED in Config Mode
switch obj.deviceState
    case 'CONFIG'
    case {'RUN','DIRECT'}
        writeline(obj.serialObj,'CM');
        readline(obj.serialObj);
        obj.deviceState = 'CONFIG';
end

% Request the empirical LED update time
writeline(obj.serialObj,'UT');
timePerLEDUpdateMicroSecs = str2double(readline(obj.serialObj));

% Validate and store the result
if isnan(timePerLEDUpdateMicroSecs) || timePerLEDUpdateMicroSecs <= 0
    warning('Invalid LED update time returned by CombiLED');
    timePerLEDUpdateMicroSecs = [];
    return
end

obj.timePerLEDUpdateMicroSecs = timePerLEDUpdateMicroSecs;

if obj.verbose
    fprintf('Time per LED update measured as %.2f microsecs\n', timePerLEDUpdateMicroSecs);
end

end