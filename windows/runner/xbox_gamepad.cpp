#include "xbox_gamepad.h"

#include <cmath>
#include <cstdlib>

namespace {

struct ButtonMapping {
  WORD mask;
  const char* name;
};

constexpr std::array<ButtonMapping, 4> kDirections = {{
    {XINPUT_GAMEPAD_DPAD_UP, "up"},
    {XINPUT_GAMEPAD_DPAD_DOWN, "down"},
    {XINPUT_GAMEPAD_DPAD_LEFT, "left"},
    {XINPUT_GAMEPAD_DPAD_RIGHT, "right"},
}};

constexpr std::array<ButtonMapping, 7> kActions = {{
    {XINPUT_GAMEPAD_A, "a"},
    {XINPUT_GAMEPAD_B, "b"},
    {XINPUT_GAMEPAD_X, "x"},
    {XINPUT_GAMEPAD_Y, "y"},
    {XINPUT_GAMEPAD_START, "menu"},
    {XINPUT_GAMEPAD_LEFT_SHOULDER, "leftBumper"},
    {XINPUT_GAMEPAD_RIGHT_SHOULDER, "rightBumper"},
}};

constexpr WORD kDirectionMask =
    XINPUT_GAMEPAD_DPAD_UP | XINPUT_GAMEPAD_DPAD_DOWN |
    XINPUT_GAMEPAD_DPAD_LEFT | XINPUT_GAMEPAD_DPAD_RIGHT;
constexpr WORD kInputMask = kDirectionMask | XINPUT_GAMEPAD_A |
                            XINPUT_GAMEPAD_B | XINPUT_GAMEPAD_X |
                            XINPUT_GAMEPAD_Y | XINPUT_GAMEPAD_START |
                            XINPUT_GAMEPAD_LEFT_SHOULDER |
                            XINPUT_GAMEPAD_RIGHT_SHOULDER;
constexpr int kStickThreshold = 16000;

WORD NavigationButtons(const XINPUT_GAMEPAD& gamepad) {
  WORD buttons = static_cast<WORD>(gamepad.wButtons & kInputMask);
  if ((buttons & kDirectionMask) != 0) {
    return buttons;
  }
  const int x = gamepad.sThumbLX;
  const int y = gamepad.sThumbLY;
  if (std::abs(x) > std::abs(y) && std::abs(x) >= kStickThreshold) {
    buttons |= x < 0 ? XINPUT_GAMEPAD_DPAD_LEFT : XINPUT_GAMEPAD_DPAD_RIGHT;
  } else if (std::abs(y) >= kStickThreshold) {
    buttons |= y < 0 ? XINPUT_GAMEPAD_DPAD_DOWN : XINPUT_GAMEPAD_DPAD_UP;
  }
  return buttons;
}

WORD WinmmNavigationButtons(const JOYINFOEX& info, const JOYCAPSW& caps) {
  WORD buttons = 0;

  // D-Pad via POV hat.
  if ((caps.wCaps & JOYCAPS_HASPOV) != 0 && info.dwPOV != JOY_POVCENTERED &&
      info.dwPOV < 36000) {
    if (info.dwPOV >= 31500 || info.dwPOV < 4500) {
      buttons |= XINPUT_GAMEPAD_DPAD_UP;
    } else if (info.dwPOV < 13500) {
      buttons |= XINPUT_GAMEPAD_DPAD_RIGHT;
    } else if (info.dwPOV < 22500) {
      buttons |= XINPUT_GAMEPAD_DPAD_DOWN;
    } else {
      buttons |= XINPUT_GAMEPAD_DPAD_LEFT;
    }
  }

  // Left stick fallback when D-Pad is neutral.
  if ((buttons & kDirectionMask) == 0 && caps.wXmax > caps.wXmin &&
      caps.wYmax > caps.wYmin) {
    const double half_x = static_cast<double>(caps.wXmax - caps.wXmin) * 0.5;
    const double half_y = static_cast<double>(caps.wYmax - caps.wYmin) * 0.5;
    const double center_x = static_cast<double>(caps.wXmin) + half_x;
    const double center_y = static_cast<double>(caps.wYmin) + half_y;
    const double nx = (static_cast<double>(info.dwXpos) - center_x) / half_x;
    const double ny = (static_cast<double>(info.dwYpos) - center_y) / half_y;
    constexpr double kDeadzone = 0.5;
    if (std::abs(nx) > std::abs(ny) && std::abs(nx) >= kDeadzone) {
      buttons |= nx < 0 ? XINPUT_GAMEPAD_DPAD_LEFT : XINPUT_GAMEPAD_DPAD_RIGHT;
    } else if (std::abs(ny) >= kDeadzone) {
      buttons |= ny < 0 ? XINPUT_GAMEPAD_DPAD_UP : XINPUT_GAMEPAD_DPAD_DOWN;
    }
  }

  const DWORD raw = info.dwButtons;
  if (caps.wMid == 0x054C || caps.wMid == 0x046D) {
    // Sony DualShock 4 / DualSense & Logitech D-Input:
    // bit 0 = Square/X, bit 1 = Cross/A, bit 2 = Circle/B, bit 3 = Triangle/Y.
    if ((raw & JOY_BUTTON2) != 0) buttons |= XINPUT_GAMEPAD_A;
    if ((raw & JOY_BUTTON3) != 0) buttons |= XINPUT_GAMEPAD_B;
    if ((raw & JOY_BUTTON1) != 0) buttons |= XINPUT_GAMEPAD_X;
    if ((raw & JOY_BUTTON4) != 0) buttons |= XINPUT_GAMEPAD_Y;
    if ((raw & JOY_BUTTON5) != 0) buttons |= XINPUT_GAMEPAD_LEFT_SHOULDER;
    if ((raw & JOY_BUTTON6) != 0) buttons |= XINPUT_GAMEPAD_RIGHT_SHOULDER;
    if ((raw & JOY_BUTTON10) != 0) buttons |= XINPUT_GAMEPAD_START;
  } else if (caps.wMid == 0x057E) {
    // Nintendo Switch Pro / Joy-Con over Windows HID:
    // bit 0 = B, bit 1 = A, bit 2 = Y, bit 3 = X.
    if ((raw & JOY_BUTTON2) != 0) buttons |= XINPUT_GAMEPAD_A;
    if ((raw & JOY_BUTTON1) != 0) buttons |= XINPUT_GAMEPAD_B;
    if ((raw & JOY_BUTTON4) != 0) buttons |= XINPUT_GAMEPAD_X;
    if ((raw & JOY_BUTTON3) != 0) buttons |= XINPUT_GAMEPAD_Y;
    if ((raw & JOY_BUTTON5) != 0) buttons |= XINPUT_GAMEPAD_LEFT_SHOULDER;
    if ((raw & JOY_BUTTON6) != 0) buttons |= XINPUT_GAMEPAD_RIGHT_SHOULDER;
    if ((raw & JOY_BUTTON10) != 0) buttons |= XINPUT_GAMEPAD_START;
  } else {
    // Generic DirectInput / HID gamepads (8BitDo, Flydigi, Betop, GameSir...).
    if ((raw & JOY_BUTTON1) != 0) buttons |= XINPUT_GAMEPAD_A;
    if ((raw & JOY_BUTTON2) != 0) buttons |= XINPUT_GAMEPAD_B;
    if ((raw & JOY_BUTTON3) != 0) buttons |= XINPUT_GAMEPAD_X;
    if ((raw & JOY_BUTTON4) != 0) buttons |= XINPUT_GAMEPAD_Y;
    if ((raw & JOY_BUTTON5) != 0) buttons |= XINPUT_GAMEPAD_LEFT_SHOULDER;
    if ((raw & JOY_BUTTON6) != 0) buttons |= XINPUT_GAMEPAD_RIGHT_SHOULDER;
    if ((raw & (JOY_BUTTON8 | JOY_BUTTON10)) != 0) {
      buttons |= XINPUT_GAMEPAD_START;
    }
  }
  return buttons;
}

}  // namespace

void XboxGamepad::EmitDelta(
    DeviceState& device, WORD buttons, ULONGLONG now, bool suppress_emit,
    const std::function<void(const char*)>& on_press) {
  if (!device.armed) {
    device.previous_buttons = buttons;
    device.armed = true;
    for (size_t index = 0; index < kDirections.size(); ++index) {
      device.next_direction_repeat[index] =
          (buttons & kDirections[index].mask) != 0 ? ~0ULL : 0;
    }
    return;
  }

  if (suppress_emit) {
    device.previous_buttons = buttons;
    return;
  }

  const WORD newly_pressed =
      static_cast<WORD>(buttons & ~device.previous_buttons);
  for (size_t index = 0; index < kDirections.size(); ++index) {
    const auto& direction = kDirections[index];
    if ((newly_pressed & direction.mask) != 0) {
      on_press(direction.name);
      device.next_direction_repeat[index] = now + 350;
    } else if ((buttons & direction.mask) != 0 &&
               now >= device.next_direction_repeat[index]) {
      on_press(direction.name);
      device.next_direction_repeat[index] = now + 120;
    }
  }
  for (const auto& action : kActions) {
    if ((newly_pressed & action.mask) != 0) {
      on_press(action.name);
    }
  }
  device.previous_buttons = buttons;
}

bool XboxGamepad::HasConnectedDevice() const {
  for (const auto& device : xinput_devices_) {
    if (device.connected) {
      return true;
    }
  }
  for (const auto& entry : winmm_devices_) {
    if (entry.state.connected) {
      return true;
    }
  }
  return false;
}

bool XboxGamepad::CheckConnected() {
  for (DWORD index = 0; index < XUSER_MAX_COUNT; ++index) {
    XINPUT_STATE state{};
    if (XInputGetState(index, &state) == ERROR_SUCCESS) {
      xinput_devices_[index].connected = true;
    } else {
      xinput_devices_[index].connected = false;
      xinput_devices_[index].armed = false;
      xinput_devices_[index].previous_buttons = 0;
    }
  }
  const UINT num_devs = joyGetNumDevs();
  const size_t limit = num_devs < kMaxWinmmDevices
                           ? static_cast<size_t>(num_devs)
                           : kMaxWinmmDevices;
  for (size_t index = 0; index < limit; ++index) {
    auto& entry = winmm_devices_[index];
    JOYINFOEX info{};
    info.dwSize = sizeof(JOYINFOEX);
    info.dwFlags = JOY_RETURNALL;
    if (joyGetPosEx(static_cast<UINT>(index), &info) == JOYERR_NOERROR) {
      if (!entry.state.connected) {
        entry.caps = {};
        joyGetDevCapsW(static_cast<UINT>(index), &entry.caps,
                       sizeof(entry.caps));
        entry.state.connected = true;
      }
    } else {
      entry.state.connected = false;
      entry.state.armed = false;
      entry.state.previous_buttons = 0;
    }
  }
  const ULONGLONG now = GetTickCount64();
  next_xinput_search_ = now + 1000;
  next_winmm_search_ = now + 1000;
  last_reported_connected_ = HasConnectedDevice();
  return last_reported_connected_;
}

void XboxGamepad::Poll(
    bool foreground, const std::function<void(const char*)>& on_press,
    const std::function<void(bool)>& on_connection_changed) {
  const ULONGLONG now = GetTickCount64();

  // 1. Poll all 4 XInput slots (scan disconnected slots once per second).
  const bool search_xinput = now >= next_xinput_search_;
  if (search_xinput) {
    next_xinput_search_ = now + 1000;
  }
  bool any_xinput_connected = false;
  for (DWORD index = 0; index < XUSER_MAX_COUNT; ++index) {
    auto& device = xinput_devices_[index];
    if (!device.connected && !search_xinput) {
      continue;
    }
    XINPUT_STATE state{};
    if (XInputGetState(index, &state) != ERROR_SUCCESS) {
      device.connected = false;
      device.armed = false;
      device.previous_buttons = 0;
      continue;
    }
    device.connected = true;
    any_xinput_connected = true;
    if (!foreground) {
      device.armed = false;
      continue;
    }
    const WORD buttons = NavigationButtons(state.Gamepad);
    if (buttons != 0) {
      last_xinput_activity_ = now;
    }
    EmitDelta(device, buttons, now, false, on_press);
  }

  // 2. Poll WinMM joysticks (DirectInput / HID controllers: DualShock 4,
  //    DualSense, Switch Pro, third-party D-Input/Bluetooth gamepads).
  const bool search_winmm = now >= next_winmm_search_;
  if (search_winmm) {
    next_winmm_search_ = now + 1000;
  }
  const UINT num_devs = joyGetNumDevs();
  const size_t limit = num_devs < kMaxWinmmDevices
                           ? static_cast<size_t>(num_devs)
                           : kMaxWinmmDevices;
  const bool suppress_winmm =
      any_xinput_connected && last_xinput_activity_ != 0 &&
      (now - last_xinput_activity_) < 250;

  for (size_t index = 0; index < limit; ++index) {
    auto& entry = winmm_devices_[index];
    if (!entry.state.connected && !search_winmm) {
      continue;
    }
    JOYINFOEX info{};
    info.dwSize = sizeof(JOYINFOEX);
    info.dwFlags = JOY_RETURNALL;
    if (joyGetPosEx(static_cast<UINT>(index), &info) != JOYERR_NOERROR) {
      entry.state.connected = false;
      entry.state.armed = false;
      entry.state.previous_buttons = 0;
      continue;
    }
    if (!entry.state.connected) {
      entry.caps = {};
      joyGetDevCapsW(static_cast<UINT>(index), &entry.caps, sizeof(entry.caps));
      entry.state.connected = true;
    }
    if (!foreground) {
      entry.state.armed = false;
      continue;
    }
    if (any_xinput_connected && entry.caps.wMid == 0x045E) {
      entry.state.armed = false;
      continue;
    }
    const WORD buttons = WinmmNavigationButtons(info, entry.caps);
    EmitDelta(entry.state, buttons, now, suppress_winmm, on_press);
  }

  const bool connected = HasConnectedDevice();
  if (connected != last_reported_connected_) {
    last_reported_connected_ = connected;
    if (on_connection_changed) {
      on_connection_changed(connected);
    }
  }
}
