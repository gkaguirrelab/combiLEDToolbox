function setLedThresholds(obj, ledOnThresh, ledOffThresh)

% Check that the threshold vectors match the number of primaries
if length(ledOnThresh) ~= obj.nPrimaries || length(ledOffThresh) ~= obj.nPrimaries
    warning('Length of ledOnThresh and ledOffThresh must match number of primaries');
    return
end

% Sanity check the input range (0..65535 integer scale)
mustBeInRange(ledOnThresh, 0, 65535);
mustBeInRange(ledOffThresh, 0, 65535);

% Check that we have an open connection
if isempty(obj.serialObj)
    warning('Serial connection not yet established');
    return
end

% Flush the serial port IO
flush(obj.serialObj);

% Place the CombiLED in Config Mode
switch obj.deviceState
    case 'CONFIG'
    case {'RUN','DIRECT'}
        writeline(obj.serialObj, 'CM');
        readline(obj.serialObj);
        obj.deviceState = 'CONFIG';
end

% Enter the threshold send state
writeline(obj.serialObj, 'LT');
readline(obj.serialObj);

% Send ledOnThresh values
report = 'ledOnThresh: [ ';
for ii = 1:obj.nPrimaries
    writeline(obj.serialObj, sprintf('%d', round(ledOnThresh(ii))));
    msg = readline(obj.serialObj);
    report = [report, char(msg), ' '];
end
report = [report, ']\n'];
if obj.verbose
    fprintf(report);
end

% Send ledOffThresh values
report = 'ledOffThresh: [ ';
for ii = 1:obj.nPrimaries
    writeline(obj.serialObj, sprintf('%d', round(ledOffThresh(ii))));
    msg = readline(obj.serialObj);
    report = [report, char(msg), ' '];
end
report = [report, ']\n'];
if obj.verbose
    fprintf(report);
end

end