#include "game_process.h"

#include <algorithm>
#include <utility>

namespace {

constexpr wchar_t kOverlayClass[] = L"MovieHub.GameCountdown";

std::wstring WidePath(const std::string& path) {
  if (path.empty() || path.size() > 32767) {
    return {};
  }
  const int input_size = static_cast<int>(path.size());
  const int length = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                         path.data(), input_size, nullptr, 0);
  if (length <= 0) {
    return {};
  }
  std::wstring result(static_cast<size_t>(length), L'\0');
  MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path.data(), input_size,
                      result.data(), length);
  return result;
}

bool IsGameWindow(HWND hwnd, HANDLE job) {
  DWORD pid = 0;
  GetWindowThreadProcessId(hwnd, &pid);
  if (pid == 0) {
    return false;
  }
  HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (!process) {
    return false;
  }
  BOOL in_job = FALSE;
  const bool found = IsProcessInJob(process, job, &in_job) && in_job;
  CloseHandle(process);
  return found;
}

struct GameWindowSearch {
  HANDLE job;
  HWND window = nullptr;
  int64_t area = 0;
};

BOOL CALLBACK FindGameWindow(HWND hwnd, LPARAM argument) {
  auto* search = reinterpret_cast<GameWindowSearch*>(argument);
  RECT rect{};
  if (!IsWindowVisible(hwnd) || IsIconic(hwnd) || !GetWindowRect(hwnd, &rect)) {
    return TRUE;
  }
  const auto area =
      static_cast<int64_t>(rect.right - rect.left) * (rect.bottom - rect.top);
  if (area > search->area && IsGameWindow(hwnd, search->job)) {
    search->window = hwnd;
    search->area = area;
  }
  return TRUE;
}

}  // namespace

GameProcess::~GameProcess() { Close(); }

DWORD GameProcess::Start(std::string id, const std::string& executable,
                         std::optional<int64_t> play_milliseconds,
                         int64_t save_milliseconds,
                         std::optional<COLORREF> background,
                         std::optional<COLORREF> foreground) {
  if (active()) {
    return ERROR_BUSY;
  }
  const auto path = WidePath(executable);
  const auto separator = path.find_last_of(L"\\/");
  if (separator == std::wstring::npos || path.find(L'"') != std::wstring::npos) {
    return ERROR_BAD_PATHNAME;
  }
  const auto directory = path.substr(0, separator + 1);
  auto command = L"\"" + path + L"\"";
  HANDLE job = CreateJobObjectW(nullptr, nullptr);
  if (!job) {
    return GetLastError();
  }
  JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits{};
  limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
  if (!SetInformationJobObject(job, JobObjectExtendedLimitInformation, &limits,
                               sizeof(limits))) {
    const DWORD error = GetLastError();
    CloseHandle(job);
    return error;
  }

  STARTUPINFOW startup{};
  startup.cb = sizeof(startup);
  PROCESS_INFORMATION process{};
  if (!CreateProcessW(path.c_str(), command.data(), nullptr, nullptr, FALSE,
                      CREATE_SUSPENDED, nullptr, directory.c_str(), &startup,
                      &process)) {
    const DWORD error = GetLastError();
    CloseHandle(job);
    return error;
  }
  DWORD error = ERROR_SUCCESS;
  if (!AssignProcessToJobObject(job, process.hProcess) ||
      ResumeThread(process.hThread) == static_cast<DWORD>(-1)) {
    error = GetLastError();
    TerminateProcess(process.hProcess, error);
    if (error == ERROR_SUCCESS) {
      error = ERROR_GEN_FAILURE;
    }
  }
  CloseHandle(process.hThread);
  CloseHandle(process.hProcess);
  if (error != ERROR_SUCCESS) {
    CloseHandle(job);
    return error;
  }

  job_ = job;
  id_ = std::move(id);
  background_ = background.value_or(GetSysColor(COLOR_WINDOW));
  foreground_ = foreground.value_or(GetSysColor(COLOR_WINDOWTEXT));
  started_ = GetTickCount64();
  if (play_milliseconds) {
    play_until_ = started_ + static_cast<ULONGLONG>(*play_milliseconds);
    stop_at_ = *play_until_ + static_cast<ULONGLONG>(save_milliseconds);
  }
  return ERROR_SUCCESS;
}

std::optional<GameProcess::Exit> GameProcess::Poll(HWND owner) {
  if (!active()) {
    return std::nullopt;
  }
  const auto now = GetTickCount64();
  JOBOBJECT_BASIC_ACCOUNTING_INFORMATION accounting{};
  const bool queried =
      QueryInformationJobObject(job_, JobObjectBasicAccountingInformation,
                                &accounting, sizeof(accounting), nullptr) !=
      FALSE;
  if (!queried || accounting.ActiveProcesses == 0) {
    Exit exit{id_, static_cast<int64_t>(now - started_), forced_};
    const bool restore = was_foreground_;
    Close();
    if (restore) {
      if (IsIconic(owner)) {
        ShowWindow(owner, SW_RESTORE);
      }
      SetForegroundWindow(owner);
    }
    return exit;
  }

  const HWND foreground = GetForegroundWindow();
  was_foreground_ = IsGameWindow(foreground, job_);
  if (was_foreground_) {
    game_window_ = foreground;
  }
  if (!play_until_ || now < *play_until_) {
    return std::nullopt;
  }

  if (now >= stop_at_) {
    if (!forced_) {
      forced_ = TerminateJobObject(job_, ERROR_TIMEOUT) != FALSE;
    }
    return std::nullopt;
  }
  if (!warned_) {
    warned_ = true;
    MessageBeep(MB_ICONWARNING);
  }
  if (!IsWindow(game_window_) || !IsGameWindow(game_window_, job_)) {
    GameWindowSearch search{job_};
    EnumWindows(FindGameWindow, reinterpret_cast<LPARAM>(&search));
    game_window_ = search.window;
  }
  const HWND anchor = game_window_ ? game_window_ : owner;
  if (anchor) {
    ShowCountdown(anchor, (stop_at_ - now + 999) / 1000);
  }
  return std::nullopt;
}

bool GameProcess::Activate() {
  if (!active()) {
    return false;
  }
  if (!IsWindow(game_window_) || !IsGameWindow(game_window_, job_)) {
    GameWindowSearch search{job_};
    EnumWindows(FindGameWindow, reinterpret_cast<LPARAM>(&search));
    game_window_ = search.window;
  }
  if (!game_window_) {
    return false;
  }
  if (IsIconic(game_window_)) {
    ShowWindowAsync(game_window_, SW_RESTORE);
  }
  return SetForegroundWindow(game_window_) != FALSE;
}

void GameProcess::Close() {
  if (overlay_) {
    DestroyWindow(overlay_);
    overlay_ = nullptr;
  }
  if (job_) {
    CloseHandle(job_);
    job_ = nullptr;
  }
  game_window_ = nullptr;
  id_.clear();
  countdown_.clear();
  started_ = 0;
  play_until_.reset();
  stop_at_ = 0;
  forced_ = false;
  warned_ = false;
  was_foreground_ = false;
}

void GameProcess::ShowCountdown(HWND anchor, ULONGLONG seconds) {
  if (!overlay_) {
    const HINSTANCE instance = GetModuleHandle(nullptr);
    WNDCLASSW window_class{};
    window_class.lpfnWndProc = OverlayProc;
    window_class.hInstance = instance;
    window_class.lpszClassName = kOverlayClass;
    RegisterClassW(&window_class);
    overlay_ = CreateWindowExW(
        WS_EX_TOPMOST | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW |
            WS_EX_LAYERED | WS_EX_TRANSPARENT,
        kOverlayClass, L"MovieHub", WS_POPUP, 0, 0, 0, 0, nullptr, nullptr,
        instance, this);
    if (!overlay_) {
      return;
    }
    SetLayeredWindowAttributes(overlay_, 0, 238, LWA_ALPHA);
  }
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  if (!GetMonitorInfoW(MonitorFromWindow(anchor, MONITOR_DEFAULTTONEAREST),
                       &info)) {
    return;
  }
  const RECT bounds = info.rcMonitor;
  const UINT dpi = GetDpiForWindow(anchor);
  const int scale = dpi == 0 ? 96 : static_cast<int>(dpi);
  const int width = std::min(MulDiv(520, scale, 96),
                             static_cast<int>(bounds.right - bounds.left));
  const int height = MulDiv(96, scale, 96);
  SetWindowPos(overlay_, HWND_TOPMOST,
               bounds.left + (bounds.right - bounds.left - width) / 2,
               bounds.top + MulDiv(36, scale, 96), width, height,
               SWP_NOACTIVATE | SWP_SHOWWINDOW);
  const auto next = L"\u5b58\u6863\u5012\u8ba1\u65f6  " + std::to_wstring(seconds) +
                    L" \u79d2\n\u8bf7\u4fdd\u5b58\u5e76\u9000\u51fa\u6e38\u620f";
  if (countdown_ != next) {
    countdown_ = next;
    InvalidateRect(overlay_, nullptr, FALSE);
  }
}

LRESULT CALLBACK GameProcess::OverlayProc(HWND hwnd, UINT message,
                                          WPARAM wparam, LPARAM lparam) {
  if (message == WM_NCCREATE) {
    auto* creation = reinterpret_cast<CREATESTRUCTW*>(lparam);
    SetWindowLongPtrW(hwnd, GWLP_USERDATA,
                      reinterpret_cast<LONG_PTR>(creation->lpCreateParams));
  } else if (message == WM_NCHITTEST) {
    return HTTRANSPARENT;
  } else if (message == WM_MOUSEACTIVATE) {
    return MA_NOACTIVATE;
  } else if (message == WM_PAINT) {
    const auto* self = reinterpret_cast<GameProcess*>(
        GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    PAINTSTRUCT paint{};
    HDC dc = BeginPaint(hwnd, &paint);
    RECT rect{};
    GetClientRect(hwnd, &rect);
    HBRUSH background =
        CreateSolidBrush(self ? self->background_ : GetSysColor(COLOR_WINDOW));
    FillRect(dc, &rect, background);
    DeleteObject(background);
    if (self) {
      HFONT font = CreateFontW(
          -MulDiv(24, static_cast<int>(GetDpiForWindow(hwnd)), 96), 0, 0, 0,
          FW_SEMIBOLD, FALSE, FALSE, FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
          CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH,
          L"Microsoft YaHei UI");
      const HGDIOBJ old_font = SelectObject(dc, font);
      SetBkMode(dc, TRANSPARENT);
      SetTextColor(dc, self->foreground_);
      RECT caption = rect;
      DrawTextW(dc, self->countdown_.c_str(), -1, &caption,
                DT_CENTER | DT_WORDBREAK | DT_CALCRECT);
      rect.top += (rect.bottom - rect.top - caption.bottom + caption.top) / 2;
      DrawTextW(dc, self->countdown_.c_str(), -1, &rect,
                DT_CENTER | DT_WORDBREAK | DT_NOPREFIX);
      SelectObject(dc, old_font);
      DeleteObject(font);
    }
    EndPaint(hwnd, &paint);
    return 0;
  }
  return DefWindowProcW(hwnd, message, wparam, lparam);
}
