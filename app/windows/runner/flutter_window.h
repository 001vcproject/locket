#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Secure-window channel (step 9.3): screenshot/capture
  // exclusion for sensitive screens. Kept alive for the
  // window's lifetime.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      secure_window_channel_;

  // Sensitive-clipboard channel (audit C3): copy excluded from
  // clipboard history/cloud, clear without reading.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      clipboard_channel_;

  // R-097 M29: clipboard sequence number of our sensitive
  // copy; clear only when it is unchanged (plus our unique
  // marker format), so another app's sensitive copy -- which
  // also carries the generic exclusion format -- survives.
  unsigned long clipboard_sequence_ = 0;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
