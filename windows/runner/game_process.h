#ifndef RUNNER_GAME_PROCESS_H_
#define RUNNER_GAME_PROCESS_H_

#include <windows.h>

#include <cstdint>
#include <optional>
#include <string>

class GameProcess {
 public:
  struct Exit {
    std::string id;
    int64_t elapsed_milliseconds;
    bool forced;
  };

  ~GameProcess();
  bool active() const { return job_ != nullptr; }
  const std::string& id() const { return id_; }
  DWORD Start(std::string id, const std::string& executable,
              std::optional<int64_t> play_milliseconds,
              int64_t save_milliseconds,
              std::optional<COLORREF> background = std::nullopt,
              std::optional<COLORREF> foreground = std::nullopt);
  std::optional<Exit> Poll(HWND owner);
  bool Activate();
  void Close();

 private:
  static LRESULT CALLBACK OverlayProc(HWND hwnd, UINT message, WPARAM wparam,
                                      LPARAM lparam);
  void ShowCountdown(HWND anchor, ULONGLONG seconds);

  HANDLE job_ = nullptr;
  HWND overlay_ = nullptr;
  HWND game_window_ = nullptr;
  std::string id_;
  std::wstring countdown_;
  ULONGLONG started_ = 0;
  std::optional<ULONGLONG> play_until_;
  ULONGLONG stop_at_ = 0;
  bool forced_ = false;
  bool warned_ = false;
  bool was_foreground_ = false;
  COLORREF background_ = GetSysColor(COLOR_WINDOW);
  COLORREF foreground_ = GetSysColor(COLOR_WINDOWTEXT);
};

#endif  // RUNNER_GAME_PROCESS_H_
