function setHueWalkTiming(obj,dwellDurSecs,transDurSecs)

% Validate non-negative scalar inputs
mustBeNonnegative(dwellDurSecs);
mustBeNonnegative(transDurSecs);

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

% Enter the hue walk timing send state
writeline(obj.serialObj,'HT');
readline(obj.serialObj);

% Send dwell duration, then transition duration (in seconds)
writeline(obj.serialObj,num2str(dwellDurSecs,'%.4f'));
dwellMsg = readline(obj.serialObj);

writeline(obj.serialObj,num2str(transDurSecs,'%.4f'));
transMsg = readline(obj.serialObj);

if obj.verbose
    fprintf(['Hue walk timing set to dwell = ' char(dwellMsg) ...
        ' s, transition = ' char(transMsg) ' s\n']);
end

end