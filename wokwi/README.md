# Wokwi model of the pelican crossing

1. Open https://wokwi.com and start a new **STM32 Nucleo-C031C6** project (Wokwi has no Nucleo-F401RE; the C031C6 is a Nucleo-64 with the same Arduino headers).
2. Replace the project's `diagram.json` with the one in this folder, and `sketch.ino` with this `sketch.ino`.
3. Press Start. Click the green button during the first 2 s of vehicle green to shorten the green; click the light sensor and drag the lux slider down to turn the street light on.

Notes
- Pins match the real build: D2 red_v, D3 amber_v, D4 green_v, D5 red_p, D6 green_p, D7 street light, D8 button, A0 light sensor.
- Wokwi has no bare LDR, so the photoresistor *module* (LDR + 10 kΩ) stands in for the LDR + 660 Ω divider. Its voltage goes the other way, so the sketch inverts the reading.
- Wokwi does not simulate TIM2 or the IWDG on this board, so the 10 ms tick comes from millis() and there is no watchdog. The real firmware is [`main.c`](../main.c).
- Drag the parts in the Wokwi editor to tidy the layout; the wires follow.
- The sketch uses the fixed light thresholds (150 / 250), the same as `LDR_AUTO_THRESHOLDS = 0` in `main.c`.

![Wokwi model](../images/wokwi.png)
