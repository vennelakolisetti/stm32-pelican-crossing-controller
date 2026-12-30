function build_pelican_model()
%BUILD_PELICAN_MODEL  Builds Pelican_Crossing_Stateflow.slx for EG7014 Assignment 2, Task 3.
%
%   Run this file once from MATLAB (with Simulink + Stateflow installed).
%   It creates and saves Pelican_Crossing_Stateflow.slx in the same folder.
%
%   The model mirrors main.c (STM32 RTOS version):
%
%   Chart 1  Traffic_Light_Controller  (task1 + task2, sampled every 0.1 s
%            = the 100 ms button polling period of task2)
%     S1_PED_CROSS  Red_v + Green_p            3 s           -> S2
%     S2_RED_AMBER  Red_v + Amber_v + Red_p    1 s           -> S3
%     S3_V_GREEN    Green_v + Red_p            5 s           -> S5
%                   ...or 2 s if the button was pressed in
%                   the first 2 s of S3                      -> S4
%     S4_COOLING    Green_v + Red_p            1 s           -> S5
%     S5_V_AMBER    Amber_v + Red_p            2 s           -> S1
%     A press is a released->pressed edge. Presses outside the first
%     2 s of S3 are ignored.
%
%   Chart 2  Night_Light_Control  (task3, sampled every 5 s)
%     LAMP_OFF -> LAMP_ON  when ldr_level < 150  (dark)
%     LAMP_ON  -> LAMP_OFF when ldr_level > 250  (light)   (hysteresis)
%
%   Inputs:  Button_Scenario (scripted presses) OR Manual_Push_Button
%            LDR_Light_Level (sine wave: day -> night -> day)
%   Outputs: Traffic_Scope, NightLight_Scope, State_Display, logged signals (logsout)

model  = 'Pelican_Crossing_Stateflow';
outDir = fileparts(mfilename('fullpath'));

if bdIsLoaded(model)
    close_system(model, 0);
end
if exist(fullfile(outDir, [model '.slx']), 'file')
    delete(fullfile(outDir, [model '.slx']));
end

new_system(model);
load_system('simulink');
load_system('sflib');

%% ---------------- Solver settings ----------------------------------------
% Fixed-step discrete solver with a 10 ms base step = the RTOS OS tick.
set_param(model, 'Solver', 'FixedStepDiscrete', ...
                 'FixedStep', '0.01', ...
                 'StopTime', '45');
try set_param(model, 'EnableMultiTasking', 'off'); catch, end  % R2018a+
try set_param(model, 'SolverMode', 'SingleTasking'); catch, end % older releases
try set_param(model, 'ReturnWorkspaceOutputs', 'on'); catch, end

%% ---------------- Simulink blocks -----------------------------------------
% Layout rule: every source port sits at the same height as the port it
% feeds, so all main wires are straight horizontal lines and none cross.
% Signals that would have to cross other wires (button and LDR to the
% scopes) use Goto/From tags instead of long wires.
%
%  Traffic part (top):  chart outputs 1..7 line up with scope inputs 1..7.
%  Chart: 7 outputs, 40 px apart. Scope: 8 inputs, 40 px apart, same top,
%  so its 8th input (button) sits just below the chart.
P  = 40;                 % port pitch in pixels
yT = 60;                 % top of the traffic chart and traffic scope
yC = yT + 3.5 * P;       % y of the chart input port (middle of 7 ports) = 200

% Pedestrian button: scripted scenario (deterministic demo).
% [time value] pairs, held (no interpolation). Each press lasts 0.3 s.
%   t = 1.0  press during S1             -> ignored
%   t = 4.5  0.5 s into S3 (S3 at 4 s)   -> accepted, green cut to 2 s
%   t = 16.0 3.0 s into S3 (S3 at 13 s)  -> ignored, full 5 s green
%   t = 25.5 1.5 s into S3 (S3 at 24 s)  -> accepted, green cut to 2 s
scenario = '[0 0; 1.0 1; 1.3 0; 4.5 1; 4.8 0; 16.0 1; 16.3 0; 25.5 1; 25.8 0]';

% Button_OR: 2 inputs at yC-25 and yC+25, output at yC.
add_block('simulink/Math Operations/MinMax', [model '/Button_OR'], ...
    'Function', 'max', 'Inputs', '2', ...
    'Position', [260 yC-50 290 yC+50]);
add_block('simulink/Sources/From Workspace', [model '/Button_Scenario'], ...
    'VariableName', scenario, 'SampleTime', '0.1', 'Interpolate', 'off', ...
    'OutputAfterFinalValue', 'Holding final value', ...
    'Position', [60 yC-40 190 yC-10]);              % output at yC-25

% Manual push button for a live demo (double-click the switch while running).
% Switch output at yC+25, its inputs at yC+12.5 (top) and yC+37.5 (bottom).
add_block('simulink/Signal Routing/Manual Switch', [model '/Manual_Push_Button'], ...
    'Position', [160 yC 190 yC+50]);
add_block('simulink/Sources/Constant', [model '/Released'], 'Value', '0', ...
    'Position', [80 yC+3 110 yC+22]);               % output at yC+12.5
add_block('simulink/Sources/Constant', [model '/Pressed'], 'Value', '1', ...
    'Position', [80 yC+28 110 yC+47]);              % output at yC+37.5

% Button tag for the scope (avoids a wire across the chart outputs).
add_block('simulink/Signal Routing/Goto', [model '/Goto_button'], ...
    'GotoTag', 'button', 'TagVisibility', 'local', ...
    'Position', [320 yC+70 380 yC+90]);

% Stateflow charts
add_block('sflib/Chart', [model '/Traffic_Light_Controller'], ...
    'Position', [430 yT 630 yT+7*P]);                % 7 outputs, 40 px apart

% Traffic scope: 8 inputs, 40 px apart, same top as the chart.
add_block('simulink/Sinks/Scope', [model '/Traffic_Scope'], ...
    'NumInputPorts', '8', 'Position', [900 yT 940 yT+8*P]);
add_block('simulink/Signal Routing/From', [model '/From_button'], ...
    'GotoTag', 'button', 'Position', [780 yT+7.5*P-10 840 yT+7.5*P+10]);

% State number display, fed from state_id (chart output 1, the top wire).
add_block('simulink/Sinks/Display', [model '/State_Display'], ...
    'Position', [800 yT-50 880 yT-20]);

%  Night-light part (bottom): sine -> chart -> scope input 2 in one line.
yN = 520;                % y of the night chart input/output
add_block('simulink/Sources/Sine Wave', [model '/LDR_Light_Level'], ...
    'Amplitude', '500', 'Bias', '520', 'Frequency', '2*pi/40', ...
    'Phase', 'pi/2', 'SampleTime', '0.1', ...
    'Position', [60 yN-20 100 yN+20]);
% LDR light level (ADC counts 0..4095): sine from 1020 (day) to 20 (night),
% period 40 s. At t = 15 s and t = 25 s the level is the same (~166), but the
% lamp is OFF at 15 s and ON at 25 s: this shows the hysteresis.
add_block('simulink/Signal Routing/Goto', [model '/Goto_ldr'], ...
    'GotoTag', 'ldr', 'TagVisibility', 'local', ...
    'Position', [320 yN+40 380 yN+60]);
add_block('sflib/Chart', [model '/Night_Light_Control'], ...
    'Position', [430 yN-30 630 yN+30]);
add_block('simulink/Sinks/Scope', [model '/NightLight_Scope'], ...
    'NumInputPorts', '2', 'Position', [900 yN-75 940 yN+25]);   % inputs at yN-50, yN
add_block('simulink/Signal Routing/From', [model '/From_ldr'], ...
    'GotoTag', 'ldr', 'Position', [780 yN-60 840 yN-40]);

%% ---------------- Chart 1: traffic lights ---------------------------------
rt  = sfroot;
mdl = rt.find('-isa', 'Simulink.BlockDiagram', '-and', 'Name', model);
ch  = mdl.find('-isa', 'Stateflow.Chart', '-and', 'Name', 'Traffic_Light_Controller');

ch.ActionLanguage = 'MATLAB';
ch.ChartUpdate    = 'DISCRETE';
ch.SampleTime     = '0.1';      % task2 polls the button every 100 ms

% Data (port numbers follow the order of creation)
addData(ch, 'button',  'Input',  'double');
outNames = {'state_id', 'Red_v', 'Amber_v', 'Green_v', 'Red_p', 'Green_p', 'ped_req'};
for k = 1:numel(outNames)
    addData(ch, outNames{k}, 'Output', 'double');
end
addData(ch, 'btn_prev', 'Local', 'double');

% States. Each entry action sets all five lights (as Lights_Set() does in C)
% and clears the pedestrian request (as State_Enter() does in C).
s1 = addState(ch, [30 40 230 150], { ...
    'S1_PED_CROSS'
    'entry:'
    '% Vehicles stop, pedestrians cross (3 s)'
    'Red_v = 1; Amber_v = 0; Green_v = 0;'
    'Red_p = 0; Green_p = 1;'
    'state_id = 1; ped_req = 0;'});

s2 = addState(ch, [360 40 230 150], { ...
    'S2_RED_AMBER'
    'entry:'
    '% Get ready (1 s)'
    'Red_v = 1; Amber_v = 1; Green_v = 0;'
    'Red_p = 1; Green_p = 0;'
    'state_id = 2; ped_req = 0;'});

s3 = addState(ch, [690 40 290 260], { ...
    'S3_V_GREEN'
    'entry:'
    '% Vehicles go (5 s, or 2 s after a valid press)'
    'Red_v = 0; Amber_v = 0; Green_v = 1;'
    'Red_p = 1; Green_p = 0;'
    'state_id = 3; ped_req = 0;'
    'btn_prev = button;'
    'during:'
    '% task2: new press (released->pressed edge)'
    '% only counts in the first 2 s of green'
    'if button > 0.5 && btn_prev < 0.5'
    '    if temporalCount(sec) < 2'
    '        ped_req = 1;'
    '    end'
    'end'
    'btn_prev = button;'});

s4 = addState(ch, [720 420 230 150], { ...
    'S4_COOLING'
    'entry:'
    '% Green kept 1 s more (cooling)'
    'Red_v = 0; Amber_v = 0; Green_v = 1;'
    'Red_p = 1; Green_p = 0;'
    'state_id = 4; ped_req = 0;'});

s5 = addState(ch, [360 420 230 150], { ...
    'S5_V_AMBER'
    'entry:'
    '% Vehicles prepare to stop (2 s)'
    'Red_v = 0; Amber_v = 1; Green_v = 0;'
    'Red_p = 1; Green_p = 0;'
    'state_id = 5; ped_req = 0;'});

% Default transition: system starts in S1 (as in main()).
t0 = Stateflow.Transition(ch);
t0.Destination       = s1;
t0.DestinationOClock = 0;
t0.SourceEndpoint    = t0.DestinationEndpoint - [0 30];
t0.Midpoint          = t0.DestinationEndpoint - [0 15];

% Transitions T1..T6 (same numbering as the C code comments).
addTrans(ch, s1, s2, 'after(3,sec)', 3, 9);                 % T1
addTrans(ch, s2, s3, 'after(1,sec)', 3, 9);                 % T2
tShort = addTrans(ch, s3, s4, 'after(2,sec)[ped_req == 1]', 6, 0);   % T3
tFull  = addTrans(ch, s3, s5, 'after(5,sec)', 8, 1);        % T4
addTrans(ch, s4, s5, 'after(1,sec)', 9, 3);                 % T5
addTrans(ch, s5, s1, 'after(2,sec)', 9, 6);                 % T6

% T3 (shortened green) must be checked before T4 (full green).
try
    ch.UserSpecifiedStateTransitionExecutionOrder = true;
    tShort.ExecutionOrder = 1;
    tFull.ExecutionOrder  = 2;
catch
end

addNote(ch, [30 620], sprintf([ ...
    'EG7014 Assignment 2 - Pelican crossing (mirrors task1 + task2 of main.c)\n' ...
    'Chart runs every 0.1 s (task2 button polling period).\n' ...
    'state_id: 1 = S1_PED_CROSS, 2 = S2_RED_AMBER, 3 = S3_V_GREEN, 4 = S4_COOLING, 5 = S5_V_AMBER\n' ...
    'Button pressed in the first 2 s of S3 -> green lasts 2 s + 1 s cooling = 3 s.\n' ...
    'Button pressed at any other time -> ignored, green lasts 5 s.']));

%% ---------------- Chart 2: night light ------------------------------------
nl = mdl.find('-isa', 'Stateflow.Chart', '-and', 'Name', 'Night_Light_Control');
nl.ActionLanguage = 'MATLAB';
nl.ChartUpdate    = 'DISCRETE';
nl.SampleTime     = '5';        % task3 runs every 5 s
try nl.ExecuteAtInitialization = true; catch, end  % task3 also runs once at start-up

addData(nl, 'ldr_level', 'Input',  'double');
addData(nl, 'lamp',      'Output', 'double');
addConst(nl, 'LIGHT_ON_THRESHOLD',  '150');
addConst(nl, 'LIGHT_OFF_THRESHOLD', '250');

n1 = addState(nl, [30 60 220 100], { ...
    'LAMP_OFF'
    'entry:'
    '% Daylight: street bulb off'
    'lamp = 0;'});
n2 = addState(nl, [400 60 220 100], { ...
    'LAMP_ON'
    'entry:'
    '% Night: street bulb on'
    'lamp = 1;'});

tn = Stateflow.Transition(nl);
tn.Destination       = n1;
tn.DestinationOClock = 0;
tn.SourceEndpoint    = tn.DestinationEndpoint - [0 30];
tn.Midpoint          = tn.DestinationEndpoint - [0 15];

addTrans(nl, n1, n2, '[ldr_level < LIGHT_ON_THRESHOLD]', 2, 10);
addTrans(nl, n2, n1, '[ldr_level > LIGHT_OFF_THRESHOLD]', 8, 4);

addNote(nl, [30 220], sprintf([ ...
    'Mirrors task3_NightLightControl(): runs every 5 s.\n' ...
    'Hysteresis: ON below 150 ADC counts, OFF above 250 counts.']));

%% ---------------- Wiring --------------------------------------------------
% 'smart' autorouting (R2017b+) keeps lines orthogonal and away from blocks.
L = @(src, dst, name) nameLine(addLineSmart(model, src, dst), name);
% Chart outputs: 1 state_id 2 Red_v 3 Amber_v 4 Green_v 5 Red_p 6 Green_p 7 ped_req
% Scope inputs:  1..7 the same, 8 button (from the Goto/From tag)
L('Released/1',            'Manual_Push_Button/1', '');
L('Pressed/1',             'Manual_Push_Button/2', '');
L('Button_Scenario/1',     'Button_OR/1',          'scenario');
L('Manual_Push_Button/1',  'Button_OR/2',          'manual');
L('Button_OR/1',           'Traffic_Light_Controller/1', 'button');
L('Button_OR/1',           'Goto_button/1',        '');

for k = 1:numel(outNames)
    L(sprintf('Traffic_Light_Controller/%d', k), sprintf('Traffic_Scope/%d', k), outNames{k});
end
L('From_button/1',              'Traffic_Scope/8', '');
L('Traffic_Light_Controller/1', 'State_Display/1', '');

L('LDR_Light_Level/1',      'Night_Light_Control/1', 'ldr_level');
L('LDR_Light_Level/1',      'Goto_ldr/1',            '');
L('From_ldr/1',             'NightLight_Scope/1',    '');
L('Night_Light_Control/1',  'NightLight_Scope/2',    'lamp');

% Log the named signals (replaces To Workspace blocks: no extra wires).
% run_pelican_demo reads them from out.logsout.
set_param(model, 'SignalLogging', 'on', 'SignalLoggingName', 'logsout');
logPort([model '/Traffic_Light_Controller'], 1:numel(outNames));
logPort([model '/Button_OR'], 1);
logPort([model '/LDR_Light_Level'], 1);
logPort([model '/Night_Light_Control'], 1);

% One plot per signal in the scopes (R2015a+), ignore on older releases.
setScopeLayout([model '/Traffic_Scope'],    [8 1], ...
    {'state id', 'Red_v', 'Amber_v', 'Green_v', 'Red_p', 'Green_p', 'ped_req', 'button'});
setScopeLayout([model '/NightLight_Scope'], [2 1], {'LDR level', 'lamp'});

% Model annotation
try
    a = Simulink.Annotation(model, sprintf([ ...
        'EG7014 Assignment 2 - Traffic light with pelican crossing (Task 3)\n' ...
        'Run the model, then open Traffic_Scope and NightLight_Scope.\n' ...
        'Live demo: double-click Manual_Push_Button while the model runs ' ...
        '(set Run > Simulation Pacing to 1x real time).']));
    a.Position = [60 620 700 680];
catch
end

save_system(model, fullfile(outDir, [model '.slx']));
fprintf('Saved %s\n', fullfile(outDir, [model '.slx']));
open_system(model);
end

%% ======================= helpers ==========================================
function d = addData(ch, name, scope, type)
d = Stateflow.Data(ch);
d.Name     = name;
d.Scope    = scope;
d.DataType = type;
end

function d = addConst(ch, name, value)
d = Stateflow.Data(ch);
d.Name     = name;
d.Scope    = 'Constant';
d.DataType = 'double';
d.Props.InitialValue = value;
end

function s = addState(ch, pos, lines)
s = Stateflow.State(ch);
s.LabelString = strjoin(lines(:)', newline);
s.Position    = pos;
end

function t = addTrans(ch, src, dst, label, srcClock, dstClock)
t = Stateflow.Transition(ch);
t.Source            = src;
t.Destination       = dst;
t.SourceOClock      = srcClock;
t.DestinationOClock = dstClock;
t.LabelString       = label;
end

function addNote(ch, xy, txt)
try
    n = Stateflow.Annotation(ch);
    n.Text     = txt;
    n.Position = [xy 600 90];
catch
end
end

function h = addLineSmart(model, src, dst)
try
    h = add_line(model, src, dst, 'autorouting', 'smart');
catch
    h = add_line(model, src, dst, 'autorouting', 'on');
end
end

function logPort(blk, ports)
ph = get_param(blk, 'PortHandles');
for k = ports
    set_param(ph.Outport(k), 'DataLogging', 'on');
end
end

function nameLine(h, name)
if ~isempty(name)
    try set_param(h, 'Name', name); catch, end
end
end

function setScopeLayout(blk, dims, titles)
try
    cfg = get_param(blk, 'ScopeConfiguration');
    cfg.LayoutDimensions = dims;
    for k = 1:numel(titles)
        cfg.ActiveDisplay = k;
        cfg.Title  = titles{k};
        cfg.YLimits = [-0.2 1.2];
    end
    if strcmp(titles{1}, 'state id')
        cfg.ActiveDisplay = 1; cfg.YLimits = [0 6];
    else
        cfg.ActiveDisplay = 1; cfg.YLimits = [0 1100];
    end
    cfg.TimeSpan = '45';
catch
end
end
