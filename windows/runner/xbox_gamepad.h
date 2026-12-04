#ifndef RUNNER_XBOX_GAMEPAD_H_
#define RUNNER_XBOX_GAMEPAD_H_

#include <windows.h>
#include <Xinput.h>
#include <mmsystem.h>

#include <array>
#include <functional>

class XboxGamepad {
 public:
  void Poll(bool foreground, const std::function<void(const char*)>& on_press,
            const std::function<void(bool)>& on_connection_changed = nullptr);
  bool CheckConnected();

 private:
  struct DeviceState {
    bool connected = false;
    bool armed = false;
    WORD previous_buttons = 0;
    std::array<ULONGLONG, 4> next_direction_repeat = {};
  };

  struct WinmmDevice {
    DeviceState state;
    JOYCAPSW caps = {};
  };

  static constexpr size_t kMaxWinmmDevices = 16;

  bool HasConnectedDevice() const;
  void EmitDelta(DeviceState& device, WORD buttons, ULONGLONG now,
                 bool suppress_emit,
                 const std::function<void(const char*)>& on_press);

  std::array<DeviceState, XUSER_MAX_COUNT> xinput_devices_ = {};
  std::array<WinmmDevice, kMaxWinmmDevices> winmm_devices_ = {};
  ULONGLONG next_xinput_search_ = 0;
  ULONGLONG next_winmm_search_ = 0;
  ULONGLONG last_xinput_activity_ = 0;
  bool last_reported_connected_ = false;
};

#endif  // RUNNER_XBOX_GAMEPAD_H_
