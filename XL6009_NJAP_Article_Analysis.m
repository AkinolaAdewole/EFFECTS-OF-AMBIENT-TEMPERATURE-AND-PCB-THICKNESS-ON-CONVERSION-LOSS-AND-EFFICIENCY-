%% XL6009 DC-DC Boost Converter: Article Data Analysis and Plotting
% This script reads the supplied Folarin Ex.xlsx workbook, checks its
% structure, plots the recorded numerical trends, and exports summary data.
%
% IMPORTANT:
% The workbook README identifies these data as synthetic engineering-model
% data, not measured XL6009 data. The script therefore performs data analysis
% and plotting only. It does not establish experimental validation, a
% physically validated thermal model, or causal thermal effects of PCB
% thickness.
%
% Usage:
% 1. Place this .m file and 'Folarin Ex.xlsx' in the same folder, OR
%    set dataFile below to the workbook's full path.
% 2. Run this script in MATLAB.
% 3. Figures and CSV summary are saved in the output folder.

clear; clc; close all;

%% 1. File and output-folder settings
scriptFolder = fileparts(mfilename('fullpath'));
if isempty(scriptFolder)
    scriptFolder = pwd;
end

dataFile = fullfile(scriptFolder, 'Folarin Ex.xlsx');
outputFolder = fullfile(scriptFolder, 'XL6009_Article_Results');

if ~isfile(dataFile)
    error(['Workbook not found: ' dataFile newline ...
        'Place Folarin Ex.xlsx beside this script or edit dataFile.']);
end
if ~isfolder(outputFolder)
    mkdir(outputFolder);
end

%% 2. Workbook sheets and expected variables
% The workbook contains one README sheet and nine thickness-specific sheets.
thickness_mm = [0.80 1.20 1.60 2.00 2.40 2.80 3.20 3.60 4.00];
sheetNames = {'0.80mm','1.20mm','1.60mm','2.00mm','2.40mm', ...
              '2.80mm','3.20mm','3.60mm','4.00mm'};

requiredVars = {'Temp_C','Output_V','ConversionLoss_W','SwitchingLoss_W', ...
    'Efficiency_%','Ripple_mV','Ripple_%','VoltageReg_%','InductorRipple_A'};

% Each table is stored in a structure using a valid MATLAB field name.
D = struct();
allRows = table();

for k = 1:numel(sheetNames)
    T = readtable(dataFile, 'Sheet', sheetNames{k});

    missingVars = setdiff(requiredVars, T.Properties.VariableNames);
    if ~isempty(missingVars)
        error('Sheet %s is missing columns: %s', sheetNames{k}, ...
            strjoin(missingVars, ', '));
    end

    % Keep only the expected columns and put them in a consistent order.
    T = T(:, requiredVars);
    T.PCB_Thickness_mm = repmat(thickness_mm(k), height(T), 1);

    % Check for missing or nonnumeric values in the required measurements.
    for j = 1:numel(requiredVars)
        v = T.(requiredVars{j});
        if ~isnumeric(v) || any(~isfinite(v))
            error('Invalid or missing numeric values in %s, sheet %s.', ...
                requiredVars{j}, sheetNames{k});
        end
    end

    % Ensure temperatures are ordered.
    T = sortrows(T, 'Temp_C');
    if numel(unique(T.Temp_C)) ~= height(T)
        error('Repeated temperature values found in sheet %s.', sheetNames{k});
    end

    fieldName = matlab.lang.makeValidName(['PCB_' sheetNames{k}]);
    D.(fieldName) = T;
    allRows = [allRows; T]; %#ok<AGROW>
end

%% 3. Dataset structure checks
expectedRecords = 594;
if height(allRows) ~= expectedRecords
    warning('Expected %d records but imported %d.', expectedRecords, height(allRows));
end

fprintf('Imported records: %d\n', height(allRows));
fprintf('PCB thicknesses: %d\n', numel(thickness_mm));
fprintf('Temperature range: %.0f to %.0f deg C\n', ...
    min(allRows.Temp_C), max(allRows.Temp_C));

%% 4. Plot each reported parameter against ambient temperature
% The values are plotted as supplied in the workbook. In particular,
% VoltageReg_% is retained as the source column name but labelled as
% output-voltage deviation, not load regulation.

plotSpecs = {
    'Output_V',          'Output voltage (V)',                 'Output_Voltage_vs_Temperature';
    'ConversionLoss_W',  'Conversion loss (W)',                'Conversion_Loss_vs_Temperature';
    'SwitchingLoss_W',   'Switching loss (W)',                 'Switching_Loss_vs_Temperature';
    'Efficiency_%',      'Conversion efficiency (%)',          'Efficiency_vs_Temperature';
    'Ripple_mV',         'Output-voltage ripple (mV)',         'Ripple_mV_vs_Temperature';
    'Ripple_%',          'Output-voltage ripple (%)',          'Ripple_Percent_vs_Temperature';
    'VoltageReg_%',      'Output-voltage deviation (%)',       'Output_Voltage_Deviation_vs_Temperature';
    'InductorRipple_A',  'Inductor current ripple (A)',        'Inductor_Current_Ripple_vs_Temperature'
    };

for p = 1:size(plotSpecs,1)
    variableName = plotSpecs{p,1};
    yLabelText = plotSpecs{p,2};
    fileStem = plotSpecs{p,3};

    fig = figure('Color','w','Name',yLabelText);
    hold on; box on; grid on;

    for k = 1:numel(sheetNames)
        fieldName = matlab.lang.makeValidName(['PCB_' sheetNames{k}]);
        T = D.(fieldName);
        plot(T.Temp_C, T.(variableName), 'LineWidth', 1.5, ...
            'DisplayName', sprintf('%.2f mm', thickness_mm(k)));
    end

    xlabel('Ambient temperature (^{\circ}C)');
    ylabel(yLabelText);
    title([yLabelText ' versus ambient temperature']);
    legend('Location','bestoutside');
    set(gca, 'FontName','Times New Roman', 'FontSize',11, 'LineWidth',1);
    xlim([min(allRows.Temp_C) max(allRows.Temp_C)]);

    % 300-dpi PNG for manuscript preparation and editable MATLAB FIG.
    print(fig, fullfile(outputFolder, [fileStem '.png']), '-dpng', '-r300');
    savefig(fig, fullfile(outputFolder, [fileStem '.fig']));
    close(fig);
end

%% 5. Export endpoint values for each PCB thickness
% This table reports the first and last temperature rows available in each
% thickness sheet. It does not calculate new physical model quantities.
summaryRows = table();
for k = 1:numel(sheetNames)
    fieldName = matlab.lang.makeValidName(['PCB_' sheetNames{k}]);
    T = D.(fieldName);
    [~, iLow] = min(T.Temp_C);
    [~, iHigh] = max(T.Temp_C);

    rowLow = T(iLow,:);
    rowHigh = T(iHigh,:);

    S = table(thickness_mm(k), rowLow.Temp_C, rowHigh.Temp_C, ...
        rowLow.Output_V, rowHigh.Output_V, ...
        rowLow.ConversionLoss_W, rowHigh.ConversionLoss_W, ...
        rowLow.SwitchingLoss_W, rowHigh.SwitchingLoss_W, ...
        rowLow.('Efficiency_%'), rowHigh.('Efficiency_%'), ...
        rowLow.Ripple_mV, rowHigh.Ripple_mV, ...
        rowLow.('Ripple_%'), rowHigh.('Ripple_%'), ...
        rowLow.('VoltageReg_%'), rowHigh.('VoltageReg_%'), ...
        rowLow.InductorRipple_A, rowHigh.InductorRipple_A, ...
        'VariableNames', {'PCB_Thickness_mm','Tmin_C','Tmax_C', ...
        'OutputV_at_Tmin','OutputV_at_Tmax', ...
        'ConversionLoss_at_Tmin_W','ConversionLoss_at_Tmax_W', ...
        'SwitchingLoss_at_Tmin_W','SwitchingLoss_at_Tmax_W', ...
        'Efficiency_at_Tmin_pct','Efficiency_at_Tmax_pct', ...
        'Ripple_at_Tmin_mV','Ripple_at_Tmax_mV', ...
        'Ripple_at_Tmin_pct','Ripple_at_Tmax_pct', ...
        'OutputVoltageDeviation_at_Tmin_pct', ...
        'OutputVoltageDeviation_at_Tmax_pct', ...
        'InductorRipple_at_Tmin_A','InductorRipple_at_Tmax_A'});

    summaryRows = [summaryRows; S]; %#ok<AGROW>
end

writetable(summaryRows, fullfile(outputFolder, 'XL6009_Endpoint_Summary.csv'));
writetable(allRows, fullfile(outputFolder, 'XL6009_Combined_Dataset.csv'));

%% 6. Completion message
fprintf('\nAnalysis completed.\n');
fprintf('Figures, MATLAB figure files, and CSV tables saved in:\n%s\n', outputFolder);
fprintf(['Reminder: the workbook README describes the dataset as synthetic ' ...
    'engineering-model data, not measured converter data.\n']);
