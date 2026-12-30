# STM32 Pelican Crossing Controller

Embedded system project using the **NUCLEO-F401RE** (STM32F401RE) board.

## 📌 Project Overview

This system controls a traffic light with a pelican (pedestrian) crossing. It runs on a small
time-triggered operating system written from scratch, and has:

- A five-state traffic light sequence for vehicles and pedestrians
- A pedestrian button that shortens the vehicle green, only if pressed in the first 2 s of green
- A street light that switches on automatically in the dark, using a light sensor (LDR)
- A 20 ms independent watchdog that resets the board if the software hangs
- A flashing-amber recovery phase after a watchdog reset
- Status messages over the serial port
- A matching Stateflow simulation and a Wokwi online model

## ⚙️ System Design

![Block diagram](images/block_diagram.png)

The controller is a **time-triggered co-operative (TTC) scheduler**. One hardware timer gives a
10 ms tick, and every task period and light duration is counted from it:

- TIM2 interrupts every 10 ms and only sets a flag
- The main loop counts down one counter per task and runs each task that is due
- Each task runs to completion, so no task interrupts another
- After the tasks finish, the watchdog is refreshed and the CPU sleeps (`WFI`) until the next interrupt

### Tasks

| Priority | Task | Period | Job |
|---|---|---|---|
| 1 (highest) | `task2_PelicanButtonChecking()` | 100 ms | Poll the button and accept or ignore the press |
| 2 | `task1_StateChartUpdating()` | 1 s | Update the traffic light state machine |
| 3 (lowest) | `task3_NightLightControl()` | 5 s | Read the light sensor and switch the street light |

When several tasks are due on the same tick, they run in priority order:

![Task timing](images/task_timing.png)

### Key Design Aspects

- No delay loops in the tasks: all task timing comes from the 10 ms tick
- One lamp pattern per state, set from a single state table
- Each output is written by one task only during normal running
- The button is polled, not interrupt driven, and the 100 ms polling also debounces it
- The watchdog is refreshed only after a tick has arrived **and** its tasks have finished
- An invalid state value sends the system back to S1 (vehicles on red)
- `Error_Handler` turns on both red lights and stops

## 🔧 Hardware Mapping

| Component | Pin | Header | Type |
|---|---|---|---|
| Vehicle red LED | PA10 | D2 | Output |
| Vehicle amber LED | PB3 | D3 | Output |
| Vehicle green LED | PB5 | D4 | Output |
| Pedestrian red LED | PB4 | D5 | Output |
| Pedestrian green LED | PB10 | D6 | Output |
| Street light LED | PA8 | D7 | Output |
| Pedestrian button | PA9 | D8 | Input, internal pull-up, pressed = 0 |
| Light sensor (LDR divider) | PA0 | A0 | ADC1_IN0, 12-bit |
| Timing test pin | PA6 | D12 | Output, high while the tasks run |
| Serial log | PA2 / PA3 | – | USART2, ST-LINK virtual COM port |

### Wiring

![Wiring diagram](images/wiring.png)

- **LEDs:** pin → 330 Ω resistor → LED → GND
- **Button:** D8 → button → GND (no external resistor needed)
- **Light sensor:** 3V3 → LDR → A0 → 660 Ω (two 330 Ω in series) → GND

## 🖼️ System Overview

![Prototype](images/board_annotated.jpg)

*Annotated photo of the NUCLEO-F401RE and breadboard. The board is powered and programmed through
the ST-LINK USB cable.*

## 🔁 State Machine Flow

![State machine](images/state_machine.png)

| State | Vehicles | Pedestrians | Time | Next state |
|---|---|---|---|---|
| **S1** Pedestrian cross | Red | Green | 3 s | S2 |
| **S2** Red and amber | Red + amber | Red | 1 s | S3 |
| **S3** Vehicle green | Green | Red | 5 s, or 2 s after a valid press | S5, or S4 after a valid press |
| **S4** Green cooling | Green | Red | 1 s | S5 |
| **S5** Vehicle amber | Amber | Red | 2 s | S1 |

![Cycle timeline](images/cycle_timeline.png)

- **No press:** 3 + 1 + 5 + 2 = **11 s** per cycle
- **Valid press:** 3 + 1 + 2 + 1 + 2 = **9 s** per cycle (vehicle green is 3 s in total)
- A press at any other time is ignored and is not remembered

## 🌙 Night Light

`task3` averages 8 ADC readings every 5 s. The reading falls as it gets darker. The switching levels
follow the brightest reading seen since power-on:

| Condition | Street light |
|---|---|
| Reading below 50 % of the daylight level | ON |
| Reading above 70 % of the daylight level | OFF |
| In between | Keeps its last state (hysteresis, so no flicker at dusk) |

Power the board up in normal room light with the sensor uncovered, because the first reading sets the
daylight level.

## 🛡️ Watchdog and Fault Recovery

- The independent watchdog (IWDG) has a nominal 20 ms timeout, two OS ticks. Its clock is not
  accurate, so the real value is between 13.6 and 37.6 ms
- If the timer stops or a task hangs, the watchdog is not refreshed and the board resets
- After a watchdog reset, vehicles see flashing amber and pedestrians see red for 5 s, then normal
  operation starts from S1

## 📁 Project Structure

```
stm32-pelican-crossing-controller/
├── main.c                        controller source code
├── README.md                     this file
├── images/                       photo, diagrams and results
├── simulink/
│   ├── README.md                 simulation guide
│   ├── build_pelican_model.m     builds the Simulink / Stateflow model
│   └── run_pelican_demo.m        runs the model and plots the result
└── wokwi/
    ├── README.md                 how to open the online model
    ├── diagram.json              Wokwi circuit
    └── sketch.ino                simplified Arduino version of the tasks
```

The main logic is implemented in a single file: `main.c`

## 🕹️ How to Operate

1. Optional: open a serial terminal on the ST-LINK COM port (115200, 8N1).
2. Power the board or press reset. All six LEDs turn on for 1 s (lamp test).
3. The crossing starts in S1 and the sequence repeats by itself.
4. Press the pedestrian button in the first 2 s of vehicle green. Green ends early.
5. Press it at any other time. Nothing changes and the log shows `btn ignored`.
6. Cover the light sensor. The street light turns on within 5 s. Uncover it and it turns off again.

## ⚙️ Setup & Build Instructions

1. Open **STM32CubeIDE** and create a project for the **NUCLEO-F401RE**.
2. Configure the peripherals as in the next section.
3. Replace `Core/Src/main.c` with the `main.c` from this repository. Keep `stm32f4xx_it.c` and the
   MSP files generated by CubeMX.
4. Click **Build**.
5. Connect the board over USB (ST-LINK) and click **Run** or **Debug**.

## 🧩 Peripheral Configuration (CubeMX)

In **Project Manager → Code Generator**, untick "Generate peripheral initialization as a pair of
.c/.h files" so the generated code does not clash with the `MX_..._Init()` functions in `main.c`.

| Peripheral | Settings |
|---|---|
| Clock | HSI 16 MHz, PLL M / N / P / Q = 16 / 336 / 4 / 7, SYSCLK 84 MHz, APB1 ÷2, APB2 ÷1, flash latency 2 |
| TIM2 | Internal clock, prescaler 8399, period 99, up counter, auto-reload preload on (10 ms) |
| NVIC | **TIM2 global interrupt enabled** (without it there is no OS tick) |
| ADC1 | Channel 0 (PA0), 12-bit, software start, 480 cycles sampling time |
| USART2 | 115200 baud, 8 data bits, no parity, 1 stop bit |
| GPIO outputs | PA5, PA6, PA8, PA10, PB3, PB4, PB5, PB10: push-pull, no pull, low speed |
| GPIO input | PA9: pull-up |
| IWDG | Leave disabled in CubeMX: `main.c` sets it up directly in registers |

Tick calculation: 84 MHz / ((8399 + 1) × (99 + 1)) = 100 Hz = 10 ms.

## 📊 Results

### Board

![Serial log](images/serial_log.png)

This serial log is from the prototype while the light sensor was slowly covered and uncovered. It was
recorded with an earlier build that used fixed light thresholds (150 / 250), the same as
`LDR_AUTO_THRESHOLDS = 0`.

- The light sequence ran at 3 / 1 / 5 / 2 s as designed
- The street light turned on below 150, stayed on at 154, and turned off above 250
- `ov=0` on every line: no 10 ms tick was missed

### Simulation

![Simulation result](images/simulation_result.png)

- Presses at 4.5 s and 25.5 s are accepted and the vehicle green ends early
- Presses at 1 s (pedestrian green) and 16 s (3 s into vehicle green) are ignored

The simulation uses the fixed 150 / 250 light thresholds.

| Simulink model |
|---|
| ![Simulink model](images/simulink_model.png) |

See [`simulink/README.md`](simulink/README.md) to build and run the model, and
[`wokwi/README.md`](wokwi/README.md) to try the crossing in a browser.

### Not yet tested on the board

The button window was checked in the simulation, and the watchdog recovery by design and code review.
Neither has a recorded board log yet.

## 🎛️ Changing Parameters

Edit the following in `main.c`:

| Change | Setting |
|---|---|
| Time in each state | `duration_s` column of `stateTable` |
| Button window / shortened green | `BUTTON_WINDOW_TICKS`, `GREEN_SHORT_S` |
| Task periods | `TASK1_PERIOD_TICKS`, `TASK2_PERIOD_TICKS`, `TASK3_PERIOD_TICKS` |
| OS tick | `OS_TICK_MS` **and** the TIM2 period (for 5 ms: `OS_TICK_MS` 5, period 49) |
| Street light levels | `LIGHT_ON_PERCENT`, `LIGHT_OFF_PERCENT` |
| Fixed street light thresholds | `LDR_AUTO_THRESHOLDS` = 0, then `LIGHT_ON_THRESHOLD`, `LIGHT_OFF_THRESHOLD` |
| Watchdog / serial output | `USE_IWDG`, `DEBUG_UART` (set to 0 to disable) |
| Watchdog demo | `ENABLE_FAULT_TEST` = 1, then hold the pedestrian button for 3 s to hang the CPU |

## ⚠️ Troubleshooting

### Lights stay in S1, or the board keeps resetting
- Check that the TIM2 global interrupt is enabled in CubeMX. With no tick, the watchdog resets the board

### Street light never turns on or off
- Reset the board in normal room light with the sensor uncovered
- Look at the `L=` value in the serial log. It should fall when the sensor is covered

### Button does nothing
- It only works in the first 2 s of vehicle green. The log shows `btn ok` or `btn ignored`
- Check that the button connects D8 to GND

### Build errors
- Make sure the project was created for the NUCLEO-F401RE
- Check that the peripheral initialization is not generated as separate .c/.h files

## ⚡ Stack

- C (STM32 HAL)
- GPIO / TIM / ADC / UART / IWDG
- Time-triggered co-operative scheduler
- MATLAB Simulink / Stateflow
- Wokwi
