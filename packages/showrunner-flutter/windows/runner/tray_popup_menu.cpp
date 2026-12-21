#include "tray_popup_menu.h"

#include <dwmapi.h>
#include <windowsx.h>

#include <algorithm>
#include <cmath>

namespace {

constexpr wchar_t kTrayPopupClassName[] = L"SHOWRUNNER_TRAY_POPUP_MENU";

#ifndef DWMWA_WINDOW_CORNER_PREFERENCE
#define DWMWA_WINDOW_CORNER_PREFERENCE 33
#endif
#ifndef DWMWA_BORDER_COLOR
#define DWMWA_BORDER_COLOR 34
#endif
#ifndef DWMWCP_ROUND
#define DWMWCP_ROUND 2
#endif

COLORREF ArgbToColorRef(uint32_t argb) {
  const BYTE r = static_cast<BYTE>((argb >> 16) & 0xFF);
  const BYTE g = static_cast<BYTE>((argb >> 8) & 0xFF);
  const BYTE b = static_cast<BYTE>(argb & 0xFF);
  return RGB(r, g, b);
}

// Alpha-blends a foreground ARGB color onto an opaque background ARGB color.
COLORREF BlendArgbOver(uint32_t fg_argb, uint32_t bg_argb) {
  const int a = static_cast<int>((fg_argb >> 24) & 0xFF);
  if (a >= 255) return ArgbToColorRef(fg_argb);
  const int fg_r = static_cast<int>((fg_argb >> 16) & 0xFF);
  const int fg_g = static_cast<int>((fg_argb >> 8) & 0xFF);
  const int fg_b = static_cast<int>(fg_argb & 0xFF);
  const int bg_r = static_cast<int>((bg_argb >> 16) & 0xFF);
  const int bg_g = static_cast<int>((bg_argb >> 8) & 0xFF);
  const int bg_b = static_cast<int>(bg_argb & 0xFF);
  const int r = (fg_r * a + bg_r * (255 - a)) / 255;
  const int g = (fg_g * a + bg_g * (255 - a)) / 255;
  const int b = (fg_b * a + bg_b * (255 - a)) / 255;
  return RGB(static_cast<BYTE>(r), static_cast<BYTE>(g), static_cast<BYTE>(b));
}

void FillRoundedRect(HDC hdc, const RECT& rc, int radius, COLORREF fill) {
  HBRUSH brush = CreateSolidBrush(fill);
  HPEN pen = CreatePen(PS_SOLID, 1, fill);
  HGDIOBJ old_brush = SelectObject(hdc, brush);
  HGDIOBJ old_pen = SelectObject(hdc, pen);
  RoundRect(hdc, rc.left, rc.top, rc.right, rc.bottom, radius * 2, radius * 2);
  SelectObject(hdc, old_brush);
  SelectObject(hdc, old_pen);
  DeleteObject(brush);
  DeleteObject(pen);
}

UINT QueryPointDpi(POINT pt) {
  HMONITOR monitor = MonitorFromPoint(pt, MONITOR_DEFAULTTONEAREST);
  if (monitor == nullptr) return 96;
  using GetDpiForMonitorFn = HRESULT(WINAPI*)(HMONITOR, int, UINT*, UINT*);
  HMODULE shcore = LoadLibraryW(L"shcore.dll");
  if (shcore != nullptr) {
    auto fn = reinterpret_cast<GetDpiForMonitorFn>(
        GetProcAddress(shcore, "GetDpiForMonitor"));
    if (fn != nullptr) {
      UINT dpi_x = 96;
      UINT dpi_y = 96;
      if (SUCCEEDED(fn(monitor, 0 /* MDT_EFFECTIVE_DPI */, &dpi_x, &dpi_y)) &&
          dpi_x > 0) {
        FreeLibrary(shcore);
        return dpi_x;
      }
    }
    FreeLibrary(shcore);
  }
  return 96;
}

}  // namespace

TrayPopupMenu::~TrayPopupMenu() { Dismiss(); }

int TrayPopupMenu::Scale(int logical_px) const {
  return MulDiv(logical_px, static_cast<int>(dpi_), 96);
}

void TrayPopupMenu::Show(HWND owner, std::vector<TrayPopupItem> items,
                         const TrayPopupTheme& theme,
                         std::function<void(const std::string&)> on_selected,
                         std::function<void()> on_dismissed) {
  Dismiss();

  if (items.empty()) {
    if (on_dismissed) on_dismissed();
    return;
  }

  items_ = std::move(items);
  theme_ = theme;
  on_selected_ = std::move(on_selected);
  on_dismissed_ = std::move(on_dismissed);
  hovered_index_ = -1;
  tracking_mouse_ = false;
  closing_ = false;

  POINT cursor{};
  GetCursorPos(&cursor);
  dpi_ = QueryPointDpi(cursor);

  HINSTANCE instance = GetModuleHandleW(nullptr);
  WNDCLASSEXW wc{};
  wc.cbSize = sizeof(wc);
  wc.style = CS_HREDRAW | CS_VREDRAW | CS_DROPSHADOW;
  wc.lpfnWndProc = &TrayPopupMenu::WindowProc;
  wc.hInstance = instance;
  wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
  wc.lpszClassName = kTrayPopupClassName;
  RegisterClassExW(&wc);

  ComputeLayout(dpi_);

  MONITORINFO monitor_info{};
  monitor_info.cbSize = sizeof(monitor_info);
  HMONITOR monitor = MonitorFromPoint(cursor, MONITOR_DEFAULTTONEAREST);
  RECT work{0, 0, GetSystemMetrics(SM_CXSCREEN), GetSystemMetrics(SM_CYSCREEN)};
  if (monitor != nullptr && GetMonitorInfoW(monitor, &monitor_info)) {
    work = monitor_info.rcWork;
  }

  // Anchor cleanly relative to taskbar or tray overflow popup.
  const int margin = Scale(6);
  int x = cursor.x;
  int y = cursor.y - height_;
  if (cursor.y >= work.bottom) {
    // Invoked from bottom taskbar: center horizontally above the tray icon.
    x = cursor.x - width_ / 2;
    y = work.bottom - height_ - margin;
  } else if (cursor.y <= work.top) {
    // Invoked from top taskbar: center horizontally below the tray icon.
    x = cursor.x - width_ / 2;
    y = work.top + margin;
  } else if (cursor.x >= work.right) {
    // Invoked from right taskbar: place flush to the left of the taskbar.
    x = work.right - width_ - margin;
    y = cursor.y - height_ / 2;
  } else if (cursor.x <= work.left) {
    // Invoked from left taskbar: place flush to the right of the taskbar.
    x = work.left + margin;
    y = cursor.y - height_ / 2;
  } else if (y < work.top) {
    y = cursor.y;
  }

  if (x + width_ > work.right - margin) {
    x = work.right - width_ - margin;
  }
  if (x < work.left + margin) {
    x = work.left + margin;
  }
  if (y + height_ > work.bottom - margin) {
    y = work.bottom - height_ - margin;
  }
  if (y < work.top + margin) {
    y = work.top + margin;
  }

  hwnd_ = CreateWindowExW(
      WS_EX_TOPMOST | WS_EX_TOOLWINDOW, kTrayPopupClassName, L"", WS_POPUP, x,
      y, width_, height_, owner, nullptr, instance, this);
  if (hwnd_ == nullptr) {
    Finish(nullptr);
    return;
  }

  const DWORD corner = DWMWCP_ROUND;
  DwmSetWindowAttribute(hwnd_, DWMWA_WINDOW_CORNER_PREFERENCE, &corner,
                        sizeof(corner));
  const COLORREF border_color = ArgbToColorRef(theme_.border);
  DwmSetWindowAttribute(hwnd_, DWMWA_BORDER_COLOR, &border_color,
                        sizeof(border_color));

  ShowWindow(hwnd_, SW_SHOW);
  SetForegroundWindow(hwnd_);
  SetFocus(hwnd_);
  InvalidateRect(hwnd_, nullptr, FALSE);
}

void TrayPopupMenu::Dismiss() {
  if (hwnd_ == nullptr && font_ == nullptr) return;
  Finish(nullptr);
}

void TrayPopupMenu::ComputeLayout(UINT dpi) {
  dpi_ = dpi;
  if (font_ != nullptr) {
    DeleteObject(font_);
    font_ = nullptr;
  }

  LOGFONTW lf{};
  lf.lfHeight = -MulDiv(10, static_cast<int>(dpi_), 72);
  lf.lfWeight = FW_NORMAL;
  lf.lfQuality = CLEARTYPE_QUALITY;
  wcscpy_s(lf.lfFaceName, L"Segoe UI");
  font_ = CreateFontIndirectW(&lf);

  const int pad_x = Scale(6);
  const int pad_y = Scale(6);
  const int item_h = Scale(32);
  const int sep_h = Scale(9);
  const int text_pad_x = Scale(12);
  const int min_w = Scale(196);
  const int max_w = Scale(320);

  HDC screen_dc = GetDC(nullptr);
  HGDIOBJ old_font =
      (screen_dc != nullptr && font_ != nullptr) ? SelectObject(screen_dc, font_)
                                                 : nullptr;
  int max_text_w = 0;
  for (const auto& item : items_) {
    if (item.is_separator || screen_dc == nullptr) continue;
    SIZE sz{};
    if (GetTextExtentPoint32W(screen_dc, item.label.c_str(),
                              static_cast<int>(item.label.size()), &sz)) {
      max_text_w = std::max(max_text_w, static_cast<int>(sz.cx));
    }
  }
  if (screen_dc != nullptr) {
    if (old_font != nullptr) SelectObject(screen_dc, old_font);
    ReleaseDC(nullptr, screen_dc);
  }

  width_ = std::clamp(max_text_w + (pad_x + text_pad_x) * 2 + Scale(12), min_w,
                      max_w);

  rows_.clear();
  rows_.reserve(items_.size());
  int y = pad_y;
  for (const auto& item : items_) {
    const int h = item.is_separator ? sep_h : item_h;
    RowLayout row{};
    row.rect = {pad_x, y, width_ - pad_x, y + h};
    row.selectable = !item.is_separator;
    rows_.push_back(row);
    y += h;
  }
  height_ = y + pad_y;
}

void TrayPopupMenu::Paint() {
  PAINTSTRUCT ps{};
  HDC dc = BeginPaint(hwnd_, &ps);
  if (dc == nullptr) return;

  RECT client{};
  GetClientRect(hwnd_, &client);
  const int w = client.right - client.left;
  const int h = client.bottom - client.top;

  HDC mem_dc = CreateCompatibleDC(dc);
  HBITMAP bmp = CreateCompatibleBitmap(dc, w, h);
  HGDIOBJ old_bmp = SelectObject(mem_dc, bmp);

  const COLORREF bg_color = ArgbToColorRef(theme_.background);
  const COLORREF border_color = ArgbToColorRef(theme_.border);
  const COLORREF sep_color = ArgbToColorRef(theme_.separator);
  const COLORREF hover_bg = BlendArgbOver(theme_.hover, theme_.background);
  const COLORREF destructive_hover_bg =
      BlendArgbOver(theme_.destructive_hover, theme_.background);
  const COLORREF text_color = ArgbToColorRef(theme_.text);
  const COLORREF text_hover_color = ArgbToColorRef(theme_.text_hover);
  const COLORREF destructive_color = ArgbToColorRef(theme_.destructive);

  HBRUSH bg_brush = CreateSolidBrush(bg_color);
  FillRect(mem_dc, &client, bg_brush);
  DeleteObject(bg_brush);

  // Subtle 1px outer frame for Windows 10 / fallback where DWM border color is
  // not supported.
  HBRUSH frame_brush = CreateSolidBrush(border_color);
  FrameRect(mem_dc, &client, frame_brush);
  DeleteObject(frame_brush);

  HGDIOBJ old_font =
      (font_ != nullptr) ? SelectObject(mem_dc, font_) : nullptr;
  SetBkMode(mem_dc, TRANSPARENT);

  const int corner_radius = Scale(5);
  const int text_pad_x = Scale(12);
  const int sep_pad_x = Scale(8);

  for (size_t i = 0; i < items_.size(); ++i) {
    const auto& item = items_[i];
    const auto& row = rows_[i];
    if (item.is_separator) {
      const int mid_y = (row.rect.top + row.rect.bottom) / 2;
      RECT line{row.rect.left + sep_pad_x, mid_y, row.rect.right - sep_pad_x,
                mid_y + 1};
      HBRUSH sep_brush = CreateSolidBrush(sep_color);
      FillRect(mem_dc, &line, sep_brush);
      DeleteObject(sep_brush);
      continue;
    }

    const bool hovered = static_cast<int>(i) == hovered_index_;
    if (hovered) {
      FillRoundedRect(mem_dc, row.rect, corner_radius,
                      item.is_destructive ? destructive_hover_bg : hover_bg);
    }

    COLORREF fg = text_color;
    if (item.is_destructive) {
      fg = destructive_color;
    } else if (hovered) {
      fg = text_hover_color;
    }
    SetTextColor(mem_dc, fg);

    RECT text_rc = row.rect;
    text_rc.left += text_pad_x;
    text_rc.right -= text_pad_x;
    DrawTextW(mem_dc, item.label.c_str(), static_cast<int>(item.label.size()),
              &text_rc, DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS);
  }

  if (old_font != nullptr) SelectObject(mem_dc, old_font);
  BitBlt(dc, 0, 0, w, h, mem_dc, 0, 0, SRCCOPY);
  SelectObject(mem_dc, old_bmp);
  DeleteObject(bmp);
  DeleteDC(mem_dc);
  EndPaint(hwnd_, &ps);
}

int TrayPopupMenu::HitTest(POINT client_pt) const {
  for (size_t i = 0; i < rows_.size(); ++i) {
    if (rows_[i].selectable && PtInRect(&rows_[i].rect, client_pt)) {
      return static_cast<int>(i);
    }
  }
  return -1;
}

void TrayPopupMenu::MoveSelection(int delta) {
  if (rows_.empty()) return;
  const int count = static_cast<int>(rows_.size());
  int idx = hovered_index_;
  for (int step = 0; step < count; ++step) {
    if (idx < 0) {
      idx = delta > 0 ? 0 : count - 1;
    } else {
      idx = (idx + delta + count) % count;
    }
    if (rows_[static_cast<size_t>(idx)].selectable) {
      hovered_index_ = idx;
      InvalidateRect(hwnd_, nullptr, FALSE);
      return;
    }
  }
}

void TrayPopupMenu::ActivateIndex(int index) {
  if (index < 0 || index >= static_cast<int>(items_.size())) return;
  if (items_[static_cast<size_t>(index)].is_separator) return;
  const std::string key = items_[static_cast<size_t>(index)].key;
  Finish(&key);
}

void TrayPopupMenu::Finish(const std::string* selected_key) {
  if (closing_) return;
  closing_ = true;

  auto on_selected = std::move(on_selected_);
  auto on_dismissed = std::move(on_dismissed_);
  on_selected_ = nullptr;
  on_dismissed_ = nullptr;

  if (hwnd_ != nullptr) {
    HWND target = hwnd_;
    hwnd_ = nullptr;
    SetWindowLongPtrW(target, GWLP_USERDATA, 0);
    DestroyWindow(target);
  }
  if (font_ != nullptr) {
    DeleteObject(font_);
    font_ = nullptr;
  }
  items_.clear();
  rows_.clear();
  hovered_index_ = -1;
  tracking_mouse_ = false;
  closing_ = false;

  if (selected_key != nullptr) {
    if (on_selected) on_selected(*selected_key);
  } else {
    if (on_dismissed) on_dismissed();
  }
}

LRESULT TrayPopupMenu::HandleMessage(UINT message, WPARAM wparam,
                                     LPARAM lparam) {
  switch (message) {
    case WM_PAINT:
      Paint();
      return 0;
    case WM_ERASEBKGND:
      return 1;
    case WM_MOUSEMOVE: {
      if (!tracking_mouse_) {
        TRACKMOUSEEVENT tme{};
        tme.cbSize = sizeof(tme);
        tme.dwFlags = TME_LEAVE;
        tme.hwndTrack = hwnd_;
        TrackMouseEvent(&tme);
        tracking_mouse_ = true;
      }
      POINT pt{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
      const int hit = HitTest(pt);
      if (hit != hovered_index_) {
        hovered_index_ = hit;
        InvalidateRect(hwnd_, nullptr, FALSE);
      }
      return 0;
    }
    case WM_MOUSELEAVE:
      tracking_mouse_ = false;
      if (hovered_index_ != -1) {
        hovered_index_ = -1;
        InvalidateRect(hwnd_, nullptr, FALSE);
      }
      return 0;
    case WM_LBUTTONUP: {
      POINT pt{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
      const int hit = HitTest(pt);
      if (hit >= 0) {
        ActivateIndex(hit);
      }
      return 0;
    }
    case WM_KEYDOWN:
      if (wparam == VK_ESCAPE) {
        Finish(nullptr);
        return 0;
      }
      if (wparam == VK_DOWN) {
        MoveSelection(1);
        return 0;
      }
      if (wparam == VK_UP) {
        MoveSelection(-1);
        return 0;
      }
      if (wparam == VK_RETURN && hovered_index_ >= 0) {
        ActivateIndex(hovered_index_);
        return 0;
      }
      return 0;
    case WM_ACTIVATE:
      if (LOWORD(wparam) == WA_INACTIVE) {
        Finish(nullptr);
      }
      return 0;
    case WM_KILLFOCUS:
      Finish(nullptr);
      return 0;
    case WM_DESTROY:
      if (!closing_) {
        hwnd_ = nullptr;
        Finish(nullptr);
      }
      return 0;
  }
  return DefWindowProcW(hwnd_, message, wparam, lparam);
}

// static
LRESULT CALLBACK TrayPopupMenu::WindowProc(HWND hwnd, UINT message,
                                           WPARAM wparam, LPARAM lparam) {
  TrayPopupMenu* self = nullptr;
  if (message == WM_NCCREATE) {
    auto* cs = reinterpret_cast<CREATESTRUCTW*>(lparam);
    self = static_cast<TrayPopupMenu*>(cs->lpCreateParams);
    SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
    self->hwnd_ = hwnd;
  } else {
    self = reinterpret_cast<TrayPopupMenu*>(
        GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  }
  if (self != nullptr) {
    return self->HandleMessage(message, wparam, lparam);
  }
  return DefWindowProcW(hwnd, message, wparam, lparam);
}
