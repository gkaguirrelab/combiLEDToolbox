function setHueRing(obj,hueRingInput)

% Accept either a modResult struct with a hueRing field or an 8x6 matrix
if isstruct(hueRingInput)
    if ~isfield(hueRingInput,'hueRing') || isempty(hueRingInput.hueRing)
        warning('Passed modResult does not contain a non-empty hueRing field');
        return
    end
    hueRing = hueRingInput.hueRing;
else
    hueRing = hueRingInput;
end

% Check dimensions match [nPrimaries x nHues]
if size(hueRing,1) ~= obj.nPrimaries || size(hueRing,2) ~= obj.nHues
    warning('hueRing must be a %d x %d [nPrimaries x nHues] matrix', ...
        obj.nPrimaries, obj.nHues);
    return
end

% Sanity check the settings range
mustBeInRange(hueRing,0,1);

% Store in the object
obj.hueSettings = hueRing;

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

% Enter the hue settings send state
writeline(obj.serialObj,'HS');
readline(obj.serialObj);

% Send the hue settings hue-by-hue (8 LEDs for Hue 1, ..., Hue 6)
for hh = 1:obj.nHues
    report = sprintf('hueSettings(%d): [ ', hh);
    for ii = 1:obj.nPrimaries
        writeline(obj.serialObj,num2str(hueRing(ii,hh),'%.5f'));
        msg = readline(obj.serialObj);
        report = [report, char(msg), ' '];
    end
    report = [report,']\n'];
    if obj.verbose
        fprintf(report);
    end
end

end