// Pelican crossing - Wokwi model of the EG7014 design (Arduino core on the
// Wokwi Nucleo-C031C6, the closest Nucleo-64 that Wokwi simulates).
// Same pins on the Arduino headers as the real Nucleo-F401RE build:
//   D2 red_v, D3 amber_v, D4 green_v, D5 red_p, D6 green_p, D7 street light,
//   D8 pedestrian button (to GND, internal pull-up), A0 light sensor.
// The 10 ms OS tick is made from millis() here because Wokwi does not
// simulate TIM2 or the IWDG on this board; the task structure, periods,
// priorities, states and thresholds match main.c.

const uint8_t RED_V = D2, AMB_V = D3, GRN_V = D4, RED_P = D5, GRN_P = D6;
const uint8_t STREET = D7, BUTTON = D8, LDR = A0;

enum State { S1_PED_CROSS = 1, S2_RED_AMBER, S3_GREEN, S4_GREEN_COOLING, S5_AMBER };

const uint16_t task1Period = 100, task2Period = 10, task3Period = 500; // in 10 ms ticks
const uint16_t BUTTON_WINDOW_TICKS = 200;                              // first 2 s of S3
const int LDR_ON = 150, LDR_OFF = 250;                                 // street light hysteresis

volatile uint32_t os_tick_count = 0;
uint16_t task1_Counter = 0, task2_Counter = 0, task3_Counter = 0;
State current_state = S1_PED_CROSS;
uint8_t time_in_state = 0;
uint32_t state_entry_tick = 0;
bool pedestrian_request = false, button_was_pressed = false, lamp_on = false;
uint32_t last_ms = 0;

void set_traffic_lights(bool rv, bool av, bool gv, bool rp, bool gp) {
  digitalWrite(RED_V, rv); digitalWrite(AMB_V, av); digitalWrite(GRN_V, gv);
  digitalWrite(RED_P, rp); digitalWrite(GRN_P, gp);
}
void enter(State s) {
  current_state = s; time_in_state = 0; state_entry_tick = os_tick_count; pedestrian_request = false;
  switch (s) {
    case S1_PED_CROSS:     set_traffic_lights(1, 0, 0, 0, 1); break;
    case S2_RED_AMBER:     set_traffic_lights(1, 1, 0, 1, 0); break;
    case S3_GREEN:         set_traffic_lights(0, 0, 1, 1, 0); break;
    case S4_GREEN_COOLING: set_traffic_lights(0, 0, 1, 1, 0); break;
    case S5_AMBER:         set_traffic_lights(0, 1, 0, 1, 0); break;
  }
  Serial.print("["); Serial.print(millis()); Serial.print("] S"); Serial.println((int)s);
}

// task1: state chart, every 1 s
void task1_StateChartUpdating() {
  time_in_state++;
  switch (current_state) {
    case S1_PED_CROSS:     if (time_in_state >= 3) enter(S2_RED_AMBER); break;
    case S2_RED_AMBER:     if (time_in_state >= 1) enter(S3_GREEN); break;
    case S3_GREEN:
      if (pedestrian_request && time_in_state >= 2) enter(S4_GREEN_COOLING);   // T3 first
      else if (time_in_state >= 5)                  enter(S5_AMBER);           // T4
      break;
    case S4_GREEN_COOLING: if (time_in_state >= 1) enter(S5_AMBER); break;
    case S5_AMBER:         if (time_in_state >= 2) enter(S1_PED_CROSS); break;
    default:               enter(S1_PED_CROSS);                                // TF
  }
}

// task2: pedestrian button, every 100 ms (polled, no external interrupt)
void task2_PelicanButtonChecking() {
  bool pressed = (digitalRead(BUTTON) == LOW);
  if (pressed && !button_was_pressed && current_state == S3_GREEN &&
      (os_tick_count - state_entry_tick) < BUTTON_WINDOW_TICKS) {
    pedestrian_request = true;
    Serial.println("  button accepted");
  }
  button_was_pressed = pressed;
}

// task3: night light, every 5 s
void task3_NightLightControl() {
  long sum = 0;
  for (int i = 0; i < 8; i++) sum += analogRead(LDR);
  // The Wokwi sensor module gives a HIGHER voltage in the dark, the real
  // 660-ohm divider a LOWER one, so invert to keep "lower = darker".
  int level = 4095 - (int)(sum / 8);
  if (!lamp_on && level < LDR_ON)  lamp_on = true;
  if (lamp_on  && level > LDR_OFF) lamp_on = false;
  digitalWrite(STREET, lamp_on);
  Serial.print("  L="); Serial.print(level); Serial.println(lamp_on ? " lamp ON" : " lamp OFF");
}

void setup() {
  Serial.begin(115200);
  analogReadResolution(12);
  pinMode(RED_V, OUTPUT); pinMode(AMB_V, OUTPUT); pinMode(GRN_V, OUTPUT);
  pinMode(RED_P, OUTPUT); pinMode(GRN_P, OUTPUT); pinMode(STREET, OUTPUT);
  pinMode(BUTTON, INPUT_PULLUP);
  enter(S1_PED_CROSS);
  task3_NightLightControl();          // set the street light straight away
  last_ms = millis();
}

void loop() {
  if (millis() - last_ms >= 10) {     // 10 ms OS tick
    last_ms += 10;
    os_tick_count++; task1_Counter++; task2_Counter++; task3_Counter++;
    if (task2_Counter >= task2Period) { task2_Counter -= task2Period; task2_PelicanButtonChecking(); } // priority 1
    if (task1_Counter >= task1Period) { task1_Counter -= task1Period; task1_StateChartUpdating(); }   // priority 2
    if (task3_Counter >= task3Period) { task3_Counter -= task3Period; task3_NightLightControl(); }    // priority 3
  }
}
