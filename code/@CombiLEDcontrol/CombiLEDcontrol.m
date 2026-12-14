% Object to support setting the LED levels directly of the Prizmatix
% CombiLED 8-channel light engine. This routine presumes that the
% prizModulationFirmware is installed on the device.

classdef CombiLEDcontrol < handle

    properties (Constant)

        nPrimaries = 8;
        nHues = 6;
        baudrate = 57600;
        nGammaParams = 6;
    end

    % Private properties
    properties (GetAccess=private)

    end

    % Calling function can see, but not modify
    properties (SetAccess=private)

        serialObj
        deviceState
        clockAdjustFactor = 1
        timePerLEDUpdateMicroSecs = []
        settingsHigh = [1,1,1,1,1,1,1,1]
        settingsLow = [0,0,0,0,0,0,0,0]
        hueSettings = []
        identifierString % String returned by Arduino that uniquely identifies a given CombiLED

    end

    % These may be modified after object creation
    properties (SetAccess=public)

        % Verbosity
        verbose = false;

        % The polynomial fit to the gamma table data for each primary must
        % explain 99% of the root sum squared data.
        gammaFitTol = 0.01;

    end

    methods

        % Constructor
        function obj = CombiLEDcontrol(varargin)

            % input parser
            p = inputParser; p.KeepUnmatched = false;
            p.addParameter('verbose',false,@islogical);
            p.addParameter('cal',[],@isstruct);
            p.addParameter('modResult',[],@isstruct);
            p.parse(varargin{:})

            % Store the verbosity
            obj.verbose = p.Results.verbose;

            % Open the serial port
            obj.serialOpen;

            % If a cal or modResult was passed, set the gamma table. If
            % both were passed, use the modResult
            gammaTable = [];
            if ~isempty(p.Results.cal)
                calCombiID = p.Results.cal.describe.displayDeviceName;
                if strcmp(obj.identifierString,calCombiID)
                    gammaTable = p.Results.cal.processedData.gammaTable;
                else
                    error('Passed cal does not match this CombiLED ID');
                end
            end
            if ~isempty(p.Results.modResult)
                calCombiID = p.Results.modResult.meta.cal.describe.displayDeviceName;
                if strcmp(obj.identifierString,calCombiID)
                    gammaTable = p.Results.modResult.meta.cal.processedData.gammaTable;
                else
                    error('Passed modResult does not match this CombiLED ID');
                end
            end
            if ~isempty(gammaTable)
                obj.setGamma(gammaTable);
            end

            % Look for a vals file for this combiLED and update the
            % corresponding settings if available
            calDir = fullfile(tbLocateToolbox('combiLEDToolbox'),'cal');
            valFile = ['CombiLEDVals_' obj.identifierString '.mat'];
            if isfile(fullfile(calDir,valFile))
                load(fullfile(calDir,valFile),'CombiLEDVals');
                if strcmp(obj.identifierString,CombiLEDVals.ID)
                    obj.setClockAdjustFactor(CombiLEDVals.clockAdjustFactor);
                    obj.setLedThresholds(CombiLEDVals.ledOnThresh, CombiLEDVals.ledOffThresh);
                else
                    error('Strangely, the CombiLED ID in the vals file does not match its file name');
                end
            end

        end

        % Required methods
        serialOpen(obj)
        serialClose(obj)
        setPrimaries(obj,settings)
        startModulation(obj)
        stopModulation(ob)
        updateFrequency(obj,frequency)
        updateContrast(obj,contrast)
        goDark(ob)
        setFrequency(obj,frequency)
        setContrast(obj,contrast)
        setPhaseOffset(obj,phaseOffset)
        setDuration(obj,modulationDurSecs)
        setSettings(obj,modResult)
        setUnimodal(obj)
        setBimodal(obj)
        setAMIndex(obj,amplitudeIndex)
        setAMFrequency(obj,amplitudeFrequency)
        setRampIndex(obj,rampIndex)
        setRampDuration(obj,rampDurSecs)
        setStartDelay(obj,startDelaySecs)
        setCompoundModulation(obj,compoundHarmonics,compoundAmplitudes,compoundPhases)
        setWaveformIndex(obj,waveformIndex)
        setBlinkDuration(obj,blinkDurSecs)
        setHueRing(obj,hueRingInput)
        setHueWalkTiming(obj,dwellDurSecs,transDurSecs)
        setGamma(obj,gammaTable)
        setDirectModeGamma(obj,boolGammaCorrect)
        setLEDUpdateOrder(obj,ledUpdateOrder)
        quantErrorFlagByPrimary = checkForQuantizationError(obj,contrast,bitDepth)
        clockAdjustFactor = calcClockAdjustFactor(obj)
        setClockAdjustFactor(obj,clockAdjustFactor)
        setLedThresholds(obj, ledOnThresh, ledOffThresh)
        timePerLEDUpdateMicroSecs = calcTimePerLEDUpdate(obj)
        contrastScale = calcContrastAttenuation(obj,frequencies)

    end
end