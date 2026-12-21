#ifndef RUNNER_TRAY_POPUP_MENU_H_
#define RUNNER_TRAY_POPUP_MENU_H_

#include <windows.h>

#include <cstdint>
#include <functional>
#include <string>
#include <vector>

struct TrayPopupTheme {
  uint32_t background = 0xFF1D1D1D;
  uint32_t border = 0xFF262626;
  uint32_t hover = 0xFF2B2430;
  uint32_t text = 0xFFE6E6E6;
  uint32_t text_hover = 0xFFE9AAFF;
  uint32_t destructive = 0xFFFF9A9A;
  uint32_t destructive_hover = 0xFF332024;
  uint32_t separator = 0xFF262626;
};

struct TrayPopupItem {
  std::string key;
  std::wstring label;
  bool is_separator = false;
  bool is_destructive = false;
};

// Lightweight native borderless popup menu styled with ShowRunner's design
// tokens. Positions at the current cursor location clamped to the monitor work
// area, supports mouse hover and keyboard navigation, and dismisses on focus
// loss or Escape.
class TrayPopupMenu {
 public:
  TrayPopupMenu() = default;
  ~TrayPopupMenu();

  TrayPopupMenu(const TrayPopupMenu&) = delete;
  TrayPopupMenu& operator=(const TrayPopupMenu&) = delete;

  void Show(HWND owner, std::vector<TrayPopupItem> items,
            const TrayPopupTheme& theme,
            std::function<void(const std::string&)> on_selected,
            std::function<void()> on_dismissed);

  void Dismiss();

 private:
  struct RowLayout {
    RECT rect{};
    bool selectable = false;
  };

  static LRESULT CALLBACK WindowProc(HWND hwnd, UINT message, WPARAM wparam,
                                     LPARAM lparam);
  LRESULT HandleMessage(UINT message, WPARAM wparam, LPARAM lparam);
  void ComputeLayout(UINT dpi);
  void Paint();
  int HitTest(POINT client_pt) const;
  void MoveSelection(int delta);
  void ActivateIndex(int index);
  void Finish(const std::string* selected_key);
  int Scale(int logical_px) const;

  HWND hwnd_ = nullptr;
  HFONT font_ = nullptr;
  UINT dpi_ = 96;
  int width_ = 0;
  int height_ = 0;
  int hovered_index_ = -1;
  bool tracking_mouse_ = false;
  bool closing_ = false;

  TrayPopupTheme theme_;
  std::vector<TrayPopupItem> items_;
  std::vector<RowLayout> rows_;
  std::function<void(const std::string&)> on_selected_;
  std::function<void()> on_dismissed_;
};

#endif  // RUNNER_TRAY_POPUP_MENU_H_
