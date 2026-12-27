#include "flutter_window.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

// WDA_EXCLUDEFROMCAPTURE (Windows 10 2004+): the window is shown
// on screen but excluded from screenshots and screen capture.
// Older SDKs may not define it.
#ifndef WDA_EXCLUDEFROMCAPTURE
#define WDA_EXCLUDEFROMCAPTURE 0x00000011
#endif
#ifndef WDA_NONE
#define WDA_NONE 0x00000000
#endif

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // Secure-window channel (step 9.3), same contract as Android
  // FLAG_SECURE in MainActivity: Dart counts holders (PIN page,
  // vault, recovery key) and sends setSecure true/false. On
  // Windows this maps to SetWindowDisplayAffinity with
  // WDA_EXCLUDEFROMCAPTURE, so sensitive screens are excluded
  // from screenshots/capture while staying visible. If the OS
  // refuses (older Windows), the call still succeeds from
  // Dart's point of view and the app keeps working; the limit
  // is documented in SECURITY.md.
  secure_window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "ir.locket.locket/secure_window",
          &flutter::StandardMethodCodec::GetInstance());
  secure_window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "setSecure") {
          const bool* secure =
              std::get_if<bool>(call.arguments());
          if (secure == nullptr) {
            // Phase-9 audit: never fail open on a bad argument.
            result->Error("bad_args", "setSecure needs a bool");
            return;
          }
          const DWORD affinity =
              *secure ? WDA_EXCLUDEFROMCAPTURE : WDA_NONE;
          if (!::SetWindowDisplayAffinity(GetHandle(), affinity)) {
            result->Error("affinity_failed",
                          "SetWindowDisplayAffinity refused");
            return;
          }
          result->Success();
        } else {
          result->NotImplemented();
        }
      });


  // Sensitive clipboard (audit C3), same contract as Android:
  // copySensitive writes CF_UNICODETEXT plus the
  // ExcludeClipboardContentFromMonitorProcessing /
  // CanIncludeInClipboardHistory / CanUploadToCloudClipboard
  // formats (DWORD 0) so secrets stay out of Win+V history and
  // cloud sync; clearSensitive empties the clipboard only when
  // our exclusion format is present, so a newer user copy is
  // left alone. No clipboard read is needed to clear.
  clipboard_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "ir.locket.locket/clipboard",
          &flutter::StandardMethodCodec::GetInstance());
  clipboard_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const UINT exclude_format = ::RegisterClipboardFormatW(
            L"ExcludeClipboardContentFromMonitorProcessing");
        const UINT marker_format = ::RegisterClipboardFormatW(
            L"ir.locket.locket.sensitive.v1");
        if (call.method_name() == "copySensitive") {
          const std::string* utf8 =
              std::get_if<std::string>(call.arguments());
          if (utf8 == nullptr) {
            result->Error("bad_args", "copySensitive needs text");
            return;
          }
          const int wide_len = ::MultiByteToWideChar(
              CP_UTF8, 0, utf8->data(), static_cast<int>(utf8->size()),
              nullptr, 0);
          std::vector<wchar_t> wide(wide_len + 1, L'\0');
          ::MultiByteToWideChar(CP_UTF8, 0, utf8->data(),
                                static_cast<int>(utf8->size()),
                                wide.data(), wide_len);
          if (!::OpenClipboard(GetHandle())) {
            result->Error("clipboard_busy", "OpenClipboard failed");
            return;
          }
          ::EmptyClipboard();
          HGLOBAL text_mem = ::GlobalAlloc(
              GMEM_MOVEABLE, (wide_len + 1) * sizeof(wchar_t));
          if (text_mem != nullptr) {
            void* locked = ::GlobalLock(text_mem);
            if (locked != nullptr) {
              memcpy(locked, wide.data(),
                     (wide_len + 1) * sizeof(wchar_t));
              ::GlobalUnlock(text_mem);
              if (::SetClipboardData(CF_UNICODETEXT, text_mem) == nullptr) {
                ::GlobalFree(text_mem);
              }
            } else {
              ::GlobalFree(text_mem);
            }
          }
          const wchar_t* flags[] = {
              L"ExcludeClipboardContentFromMonitorProcessing",
              L"CanIncludeInClipboardHistory",
              L"CanUploadToCloudClipboard",
              L"ir.locket.locket.sensitive.v1",
          };
          for (const wchar_t* name : flags) {
            const UINT format = ::RegisterClipboardFormatW(name);
            HGLOBAL flag_mem = ::GlobalAlloc(GMEM_MOVEABLE, sizeof(DWORD));
            if (format != 0 && flag_mem != nullptr) {
              void* locked = ::GlobalLock(flag_mem);
              if (locked != nullptr) {
                *static_cast<DWORD*>(locked) = 0;
                ::GlobalUnlock(flag_mem);
                if (::SetClipboardData(format, flag_mem) == nullptr) {
                  ::GlobalFree(flag_mem);
                }
              } else {
                ::GlobalFree(flag_mem);
              }
            } else if (flag_mem != nullptr) {
              ::GlobalFree(flag_mem);
            }
          }
          ::CloseClipboard();
          clipboard_sequence_ = ::GetClipboardSequenceNumber();
          result->Success();
        } else if (call.method_name() == "clearSensitive") {
          bool cleared = false;
          // R-097 M29: unique marker + unchanged sequence.
          if (clipboard_sequence_ != 0 &&
              ::GetClipboardSequenceNumber() == clipboard_sequence_ &&
              ::OpenClipboard(GetHandle())) {
            if (marker_format != 0 &&
                ::IsClipboardFormatAvailable(marker_format) &&
                exclude_format != 0 &&
                ::IsClipboardFormatAvailable(exclude_format)) {
              ::EmptyClipboard();
              cleared = true;
            }
            ::CloseClipboard();
          }
          clipboard_sequence_ = 0;
          result->Success(flutter::EncodableValue(cleared));
        } else {
          result->NotImplemented();
        }
      });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  secure_window_channel_ = nullptr;
  clipboard_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      if (flutter_controller_) {
        flutter_controller_->engine()->ReloadSystemFonts();
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
