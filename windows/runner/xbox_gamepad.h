#ifndef RUNNER_XBOX_GAMEPAD_H_
#define RUNNER_XBOX_GAMEPAD_H_

#include <windows.h>
#include <Xinput.h>

#include <array>
#include <functional>

class XboxGamepad {
 public:
  void Poll(bool foreground, const std::function<void(const char*)>& on_press);

 private:
  DWORD controller_ = XUSER_MAX_COUNT;
  ULONGLONG next_search_ = 0;
  std::array<ULONGLONG, 4> next_direction_repeat_ = {};
  WORD previous_buttons_ = 0;
  bool armed_ = false;
};

#endif  // RUNNER_XBOX_GAMEPAD_H_
