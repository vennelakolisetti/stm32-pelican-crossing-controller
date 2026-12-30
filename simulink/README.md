# Stateflow simulation of the pelican crossing

This folder builds `Pelican_Crossing_Stateflow.slx`, the Simulink/Stateflow model of the controller. It matches `main.c` in this repository: same state names, same lights, same timings and same button rule. The night-light chart uses the fixed thresholds 150/250, which is the C option `LDR_AUTO_THRESHOLDS = 0`; the default build uses automatic thresholds (ON below 50 %, OFF above 70 % of the daylight reference), with the same two-state hysteresis logic.

| File | What it is |
|---|---|
| `build_pelican_model.m` | Builds and saves the `.slx` automatically (run once) |
| `run_pelican_demo.m` | Runs the model, prints the state timeline, saves a figure |
| `README.md` | This guide: quick start, manual build (fallback), mapping to the C code |

Needs MATLAB with Simulink and Stateflow.

---

## 1. Quick start (5 minutes)

1. Copy this `simulink` folder to your PC and open it as the **Current Folder** in MATLAB.
2. In the Command Window type:
   ```matlab
   build_pelican_model
   ```
   It creates `Pelican_Crossing_Stateflow.slx` and opens it.
3. Press **Run** (stop time is 45 s). Double-click `Traffic_Scope` and `NightLight_Scope` to see the signals.
4. For a figure and a printed check, type:
   ```matlab
   run_pelican_demo
   ```
   Expected output:
   ```
   t =   0.0 s  -> S1_PED_CROSS
   t =   3.0 s  -> S2_RED_AMBER
   t =   4.0 s  -> S3_V_GREEN
   t =   6.0 s  -> S4_COOLING      <- press at 4.5 s accepted, green = 2 s + 1 s
   t =   7.0 s  -> S5_V_AMBER
   t =   9.0 s  -> S1_PED_CROSS
   t =  12.0 s  -> S2_RED_AMBER
   t =  13.0 s  -> S3_V_GREEN
   t =  18.0 s  -> S5_V_AMBER      <- press at 16 s (3 s into green) ignored, full 5 s
   t =  20.0 s  -> S1_PED_CROSS
   t =  23.0 s  -> S2_RED_AMBER
   t =  24.0 s  -> S3_V_GREEN
   t =  26.0 s  -> S4_COOLING      <- press at 25.5 s accepted
   t =  27.0 s  -> S5_V_AMBER
   ...
   Night light: lamp ON at t = 20 s (LDR = 20), OFF at t = 30 s (LDR = 520).
   At t = 15 s and t = 25 s the LDR reads the same (~166) but the lamp is
   OFF then ON: that is the hysteresis.
   ```
   It also saves `pelican_simulation_result.png`.

If `build_pelican_model` throws an error on your MATLAB version, build the chart by hand with section 2 (about 20 minutes).

---

## 2. Manual build in Stateflow (fallback)

### 2.1 Model settings
1. New blank Simulink model, save as `Pelican_Crossing_Stateflow.slx`.
2. **Modeling > Model Settings > Solver**: Type **Fixed-step**, Solver **discrete (no continuous states)**, Fixed-step size **0.01** (= 10 ms OS tick). Untick "Treat each discrete rate as a separate task". Stop time **45**.

### 2.2 Chart 1: `Traffic_Light_Controller`
1. Add a **Chart** from the Stateflow library and rename it `Traffic_Light_Controller`.
2. Open it, then **Modeling > Chart Properties** (or right-click > Properties): Action language **MATLAB**, Update method **Discrete**, Sample time **0.1** (task2 polls the button every 100 ms).
3. Open **Symbols pane** (Modeling > Symbols Pane) and add data, in this order so the ports match:

   | Name | Scope | Type |
   |---|---|---|
   | `button` | Input | double |
   | `state_id` | Output | double |
   | `Red_v`, `Amber_v`, `Green_v`, `Red_p`, `Green_p` | Output | double |
   | `ped_req` | Output | double |
   | `btn_prev` | Local | double |

4. Draw five states and type these labels exactly:

   **S1_PED_CROSS**
   ```
   S1_PED_CROSS
   entry:
   Red_v = 1; Amber_v = 0; Green_v = 0;
   Red_p = 0; Green_p = 1;
   state_id = 1; ped_req = 0;
   ```
   **S2_RED_AMBER**
   ```
   S2_RED_AMBER
   entry:
   Red_v = 1; Amber_v = 1; Green_v = 0;
   Red_p = 1; Green_p = 0;
   state_id = 2; ped_req = 0;
   ```
   **S3_V_GREEN**
   ```
   S3_V_GREEN
   entry:
   Red_v = 0; Amber_v = 0; Green_v = 1;
   Red_p = 1; Green_p = 0;
   state_id = 3; ped_req = 0;
   btn_prev = button;
   during:
   if button > 0.5 && btn_prev < 0.5
       if temporalCount(sec) < 2
           ped_req = 1;
       end
   end
   btn_prev = button;
   ```
   **S4_COOLING**
   ```
   S4_COOLING
   entry:
   Red_v = 0; Amber_v = 0; Green_v = 1;
   Red_p = 1; Green_p = 0;
   state_id = 4; ped_req = 0;
   ```
   **S5_V_AMBER**
   ```
   S5_V_AMBER
   entry:
   Red_v = 0; Amber_v = 1; Green_v = 0;
   Red_p = 1; Green_p = 0;
   state_id = 5; ped_req = 0;
   ```

5. Draw the default transition (the arrow with a dot) into **S1_PED_CROSS**, then these transitions:

   | # (as in main.c) | From | To | Label |
   |---|---|---|---|
   | T1 | S1_PED_CROSS | S2_RED_AMBER | `after(3,sec)` |
   | T2 | S2_RED_AMBER | S3_V_GREEN | `after(1,sec)` |
   | T3 | S3_V_GREEN | S4_COOLING | `after(2,sec)[ped_req == 1]` |
   | T4 | S3_V_GREEN | S5_V_AMBER | `after(5,sec)` |
   | T5 | S4_COOLING | S5_V_AMBER | `after(1,sec)` |
   | T6 | S5_V_AMBER | S1_PED_CROSS | `after(2,sec)` |

6. T3 must be checked before T4. Right-click T3 > **Execution Order > 1** (T4 = 2). The small number on each arrow shows the order.

### 2.3 Chart 2: `Night_Light_Control`
1. Add a second Chart, rename it `Night_Light_Control`. Properties: Action language **MATLAB**, Update method **Discrete**, Sample time **5** (task3 runs every 5 s). Tick **Execute (enter) chart at initialization**.
2. Data: `ldr_level` Input double, `lamp` Output double, `LIGHT_ON_THRESHOLD` Constant = 150, `LIGHT_OFF_THRESHOLD` Constant = 250.
3. States:
   ```
   LAMP_OFF
   entry:
   lamp = 0;
   ```
   ```
   LAMP_ON
   entry:
   lamp = 1;
   ```
4. Default transition into `LAMP_OFF`. Transitions: `LAMP_OFF -> LAMP_ON` label `[ldr_level < LIGHT_ON_THRESHOLD]`, and `LAMP_ON -> LAMP_OFF` label `[ldr_level > LIGHT_OFF_THRESHOLD]`.

### 2.4 Simulink blocks around the charts
- **Button_Scenario**: *From Workspace*. Data: `[0 0; 1.0 1; 1.3 0; 4.5 1; 4.8 0; 16.0 1; 16.3 0; 25.5 1; 25.8 0]`, Sample time 0.1, untick Interpolate data, Form output after final data value: Holding final value.
- **Manual_Push_Button**: *Manual Switch* with *Constant 0* on the top input and *Constant 1* on the bottom input.
- **Button_OR**: *MinMax* block, Function `max`, 2 inputs. Inputs: Button_Scenario and Manual_Push_Button. Output goes to the chart's `button` port.
- **LDR_Light_Level**: *Sine Wave*, Amplitude 500, Bias 520, Frequency `2*pi/40`, Phase `pi/2`, Sample time 0.1. Goes to `ldr_level`.
- **Traffic_Scope**: *Scope* with 8 inputs: `state_id`, the five lights, `ped_req`, `button`. In the scope, **View > Layout** 8 x 1 so each signal gets its own plot.
- **NightLight_Scope**: *Scope* with 2 inputs: LDR level and `lamp`.
- **Clean wiring:** put each block so its output port is level with the input it feeds, so every wire is a straight line. For the two signals that would cross other wires (button to scope input 8, LDR to night scope input 1) use a *Goto* block (tag `button` / `ldr`) next to the source and a *From* block with the same tag next to the scope.
- **Logging for `run_pelican_demo`:** right-click each named wire (`state_id`, the five lights, `ped_req`, `button`, `ldr_level`, `lamp`) and choose **Log Selected Signals**. The script reads them from `out.logsout`.

---

## 3. How it maps to the C code

| Stateflow | main.c |
|---|---|
| State names S1_PED_CROSS ... S5_V_AMBER | `TrafficState_t` enum and `stateTable[]` names |
| Entry actions set all 5 lights | `State_Enter()` -> `Lights_Set(stateTable[next].lights)` |
| `ped_req = 0` in every entry | `State_Enter()` clears `s_pedestrianRequest` |
| `after(n,sec)` | `s_secondsInState >= duration_s` in `task1_StateChartUpdating()` |
| T3 checked before T4 | `if (s_pedestrianRequest && ...) ... else if (...)` order in S3 |
| Edge detection with `btn_prev`, window `temporalCount(sec) < 2` | `task2_PelicanButtonChecking()`: `pressed && !s_buttonWasPressed`, `ticksInGreen < BUTTON_WINDOW_TICKS` |
| Chart 1 sample time 0.1 s | task2 period 100 ms |
| Chart 2 sample time 5 s, thresholds 150/250 | `task3_NightLightControl()`, `LIGHT_ON_THRESHOLD`, `LIGHT_OFF_THRESHOLD` |
| Solver fixed step 0.01 s | 10 ms OS tick (TIM2) |

Cycle lengths: no press = 3 + 1 + 5 + 2 = **11 s**; valid press = 3 + 1 + 2 + 1 + 2 = **9 s** (vehicle green 3 s in total).
