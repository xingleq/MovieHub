#include "xbox_gamepad.h"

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

}  // namespace

void XboxGamepad::Poll(bool foreground,
                       const std::function<void(const char*)>& on_press) {
  if (!foreground) {
    armed_ = false;
    return;
  }

  const ULONGLONG now = GetTickCount64();
  XINPUT_STATE state{};
  if (controller_ != XUSER_MAX_COUNT &&
      XInputGetState(controller_, &state) != ERROR_SUCCESS) {
    controller_ = XUSER_MAX_COUNT;
    armed_ = false;
    next_search_ = now;
  }
  if (controller_ == XUSER_MAX_COUNT) {
    if (now < next_search_) {
      return;
    }
    next_search_ = now + 1000;
    for (DWORD index = 0; index < XUSER_MAX_COUNT; ++index) {
      if (XInputGetState(index, &state) == ERROR_SUCCESS) {
        controller_ = index;
        break;
      }
    }
    if (controller_ == XUSER_MAX_COUNT) {
      return;
    }
  }

  const WORD buttons = NavigationButtons(state.Gamepad);
  // Wait for release after reconnecting or returning from another program.
  if (!armed_) {
    previous_buttons_ = buttons;
    armed_ = buttons == 0;
    return;
  }

  const WORD newly_pressed = static_cast<WORD>(buttons & ~previous_buttons_);
  for (size_t index = 0; index < kDirections.size(); ++index) {
    const auto& direction = kDirections[index];
    if ((newly_pressed & direction.mask) != 0) {
      on_press(direction.name);
      next_direction_repeat_[index] = now + 350;
    } else if ((buttons & direction.mask) != 0 &&
               now >= next_direction_repeat_[index]) {
      on_press(direction.name);
      next_direction_repeat_[index] = now + 120;
    }
  }
  for (const auto& action : kActions) {
    if ((newly_pressed & action.mask) != 0) {
      on_press(action.name);
    }
  }
  previous_buttons_ = buttons;
}
