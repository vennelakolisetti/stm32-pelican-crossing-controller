function run_pelican_demo(pressTimes, stopTime)
%RUN_PELICAN_DEMO  Simulates Pelican_Crossing_Stateflow.slx and plots the result.
%
%   run_pelican_demo                 default presses at 1, 4.5, 16 and 25.5 s
%   run_pelican_demo([4.5])          one early press (green cut to 3 s)
%   run_pelican_demo([7], 25)        one late press (ignored), 25 s run
%
%   Timeline with no presses: S1 0-3 s, S2 3-4 s, S3 4-9 s, ...
%   so a press 0..2 s after S3 starts is accepted, later ones are ignored.
%
%   Prints the state timeline, says which presses were accepted or ignored,
%   draws one figure and saves it as pelican_simulation_result.png
%   (white background, bold titles).

if nargin < 1 || isempty(pressTimes), pressTimes = [1 4.5 16 25.5]; end
if nargin < 2 || isempty(stopTime),   stopTime   = 45;              end

model = 'Pelican_Crossing_Stateflow';
here  = fileparts(mfilename('fullpath'));
if ~exist(fullfile(here, [model '.slx']), 'file')
    build_pelican_model();
end
load_system(fullfile(here, [model '.slx']));
% Older builds used To Workspace blocks: rebuild so signal logging is set up.
if isempty(find_system(model, 'SearchDepth', 1, 'Name', 'From_button'))
    close_system(model, 0);
    build_pelican_model();
end

% Button scenario: each press held for 0.3 s.
rows = [0 0];
for t = sort(pressTimes(:)')
    rows = [rows; t 1; t + 0.3 0]; %#ok<AGROW>
end
set_param([model '/Button_Scenario'], 'VariableName', mat2str(rows));
set_param(model, 'StopTime', num2str(stopTime));

out  = sim(model);
logs = getLogs(out);

% Common 0.1 s time base for the traffic signals.
t = (0:0.1:stopTime)';
sigs = {'state_id', 'Red_v', 'Amber_v', 'Green_v', 'Red_p', 'Green_p', 'button', 'ped_req'};
v = zeros(numel(t), numel(sigs));   % [state_id Red_v Amber_v Green_v Red_p Green_p button ped_req]
for k = 1:numel(sigs)
    v(:, k) = sampleSig(logs, sigs{k}, t);
end
sid = round(v(:, 1));
ldr  = sampleSig(logs, 'ldr_level', t);
lamp = sampleSig(logs, 'lamp', t);

names = {'S1_PED_CROSS', 'S2_RED_AMBER', 'S3_V_GREEN', 'S4_COOLING', 'S5_V_AMBER'};

fprintf('\n--- State timeline ---\n');
idx = [1; find(diff(sid) ~= 0) + 1];
for k = 1:numel(idx)
    s = sid(idx(k));
    if s >= 1 && s <= 5
        fprintf('t = %5.1f s  -> %s\n', t(idx(k)), names{s});
    end
end

fprintf('\n--- Button presses ---\n');
for p = sort(pressTimes(:)')
    j = find(t >= p - 1e-6, 1);
    if isempty(j), continue; end
    % accepted if ped_req goes high within the press
    win = t >= p - 1e-6 & t <= p + 0.35;
    if any(v(win, 8) > 0.5)
        fprintf('t = %5.1f s  press ACCEPTED (in %s) -> green shortened\n', p, names{sid(j)});
    else
        fprintf('t = %5.1f s  press IGNORED  (in %s)\n', p, names{sid(j)});
    end
end

fprintf('\n--- Night light (task3, every 5 s) ---\n');
li = [1; find(diff(lamp) ~= 0) + 1];
for k = 1:numel(li)
    fprintf('t = %5.1f s  LDR = %4.0f  lamp %s\n', t(li(k)), ldr(li(k)), ...
        ternary(lamp(li(k)) > 0.5, 'ON', 'OFF'));
end

% ---------------- Figure ----------------
% White background and bold coloured titles, also when MATLAB uses a dark theme.
f = figure('Name', 'Pelican crossing simulation', 'Color', 'w', ...
           'Position', [80 30 1000 1150]);
try theme(f, 'light'); catch, end          % R2025a+ dark mode
titles = {'Vehicle/pedestrian state (1 = S1\_PED\_CROSS ... 5 = S5\_V\_AMBER)', ...
          'Red\_v  (vehicle red)', 'Amber\_v  (vehicle amber)', 'Green\_v  (vehicle green)', ...
          'Red\_p  (pedestrian red)', 'Green\_p  (pedestrian green)', ...
          'Pedestrian push button', 'ped\_req  (valid press latched: green shortened)', ...
          'LDR light level (ADC counts), lamp ON < 150, OFF > 250', ...
          'Street lamp (night light)'};
colors = {[0.10 0.10 0.10], [0.85 0.00 0.00], [0.93 0.55 0.00], [0.00 0.55 0.00], ...
          [0.85 0.00 0.00], [0.00 0.55 0.00], [0.00 0.30 0.85], [0.50 0.00 0.60], ...
          [0.30 0.30 0.30], [0.80 0.60 0.00]};
data = [v, ldr, lamp];
n = numel(titles);
try
    tl = tiledlayout(f, n, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
    title(tl, 'Traffic light with pelican crossing - Stateflow simulation', ...
          'FontWeight', 'bold', 'FontSize', 14, 'Color', 'k');
    useTiles = true;
catch
    useTiles = false;
end
for k = 1:n
    if useTiles, ax = nexttile(tl); else, ax = subplot(n, 1, k); end
    if k == 9
        plot(ax, t, data(:, k), 'Color', colors{k}, 'LineWidth', 1.6); hold(ax, 'on');
        plot(ax, [0 stopTime], [150 150], '--', 'Color', [0.85 0 0], 'LineWidth', 1);
        plot(ax, [0 stopTime], [250 250], '--', 'Color', [0 0.3 0.85], 'LineWidth', 1);
        hold(ax, 'off'); ylim(ax, [0 1100]);
    else
        stairs(ax, t, data(:, k), 'Color', colors{k}, 'LineWidth', 2);
        if k == 1
            ylim(ax, [0.5 5.5]); set(ax, 'YTick', 1:5);
        else
            ylim(ax, [-0.2 1.3]); set(ax, 'YTick', [0 1]);
        end
    end
    title(ax, titles{k}, 'FontWeight', 'bold', 'FontSize', 11, 'Color', colors{k});
    set(ax, 'Color', 'w', 'XColor', [0.15 0.15 0.15], 'YColor', [0.15 0.15 0.15], ...
            'GridColor', [0.6 0.6 0.6], 'FontWeight', 'bold', 'Box', 'on');
    xlim(ax, [0 stopTime]); grid(ax, 'on');
    if k < n, set(ax, 'XTickLabel', []); end
end
xlabel(ax, 'Time (s)', 'FontWeight', 'bold', 'Color', 'k');

png = fullfile(here, 'pelican_simulation_result.png');
try
    exportgraphics(f, png, 'Resolution', 150);
catch
    saveas(f, png);
end
fprintf('\nFigure saved to %s\n', png);
end

function logs = getLogs(out)
if isa(out, 'Simulink.SimulationOutput')
    logs = out.get('logsout');
else
    logs = evalin('base', 'logsout');
end
end

function y = sampleSig(logs, name, t)
% Value of a logged signal at times t (held between samples).
ts = logs.getElement(name).Values;
tt = ts.Time(:);
dd = double(squeeze(ts.Data));
dd = dd(:);
[tt, iu] = unique(tt, 'last');
dd = dd(iu);
tq = t + 1e-6;                    % avoid round-off at sample instants
y = interp1(tt, dd, tq, 'previous', 'extrap');
y(tq < tt(1)) = dd(1);
end

function r = ternary(c, a, b)
if c, r = a; else, r = b; end
end
