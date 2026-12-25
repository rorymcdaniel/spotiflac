#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <shobjidl.h>
#include <windows.h>

#include <dxgi.h>

#include <string>

#include "app_actions.h"
#include "cd_profile.h"
#include "app_links/app_links_plugin_c_api.h"
#include "flutter_window.h"
#include "utils.h"

namespace {

// Per user session, so two signed-in users each get their own instance.
constexpr wchar_t kSingleInstanceMutex[] = L"Local\\com.spotiflac.cd.instance";

HWND FindInstanceWindow() {
  HWND window = nullptr;
  // A second file-manager launch can arrive before the first window exists.
  for (int attempt = 0; attempt < 50 && window == nullptr; ++attempt) {
    window = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"SpotiFLAC CD");
    if (window == nullptr) ::Sleep(100);
  }
  return window;
}

// Leaves it to the running app whether its window comes forward, which a
// song that starts playing does not need.
void ForwardActionToInstance(std::string action) {
  const HWND window = FindInstanceWindow();
  if (window == nullptr) return;
  DWORD process = 0;
  ::GetWindowThreadProcessId(window, &process);
  ::AllowSetForegroundWindow(process);
  COPYDATASTRUCT data = {};
  data.dwData = FlutterWindow::kAppActionMessage;
  data.cbData = static_cast<DWORD>(action.size());
  data.lpData = action.data();
  DWORD_PTR response = 0;
  ::SendMessageTimeoutW(window, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&data),
                        SMTO_ABORTIFHUNG, 5000, &response);
}

void ForwardAudioToInstance() {
  const HWND window = FindInstanceWindow();
  if (window == nullptr) return;
  const auto* command = ::GetCommandLineW();
  COPYDATASTRUCT data = {};
  data.dwData = FlutterWindow::kOpenAudioMessage;
  data.cbData = static_cast<DWORD>((wcslen(command) + 1) * sizeof(wchar_t));
  data.lpData = const_cast<wchar_t*>(command);
  DWORD_PTR response = 0;
  ::SendMessageTimeoutW(window, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&data),
                        SMTO_ABORTIFHUNG, 5000, &response);
  if (::IsIconic(window)) {
    ::ShowWindow(window, SW_RESTORE);
  } else if (!::IsWindowVisible(window)) {
    ::ShowWindow(window, SW_SHOW);
  }
  ::SetForegroundWindow(window);
}

constexpr UINT kAmdVendorId = 0x1002;

// Whether the adapter Direct3D 11 picks by default is an AMD one.
bool DefaultAdapterIsAmd() {
  IDXGIFactory1* factory = nullptr;
  if (FAILED(::CreateDXGIFactory1(__uuidof(IDXGIFactory1),
                                  reinterpret_cast<void**>(&factory)))) {
    return false;
  }
  bool amd = false;
  IDXGIAdapter1* adapter = nullptr;
  if (SUCCEEDED(factory->EnumAdapters1(0, &adapter))) {
    DXGI_ADAPTER_DESC1 description = {};
    amd = SUCCEEDED(adapter->GetDesc1(&description)) &&
          description.VendorId == kAmdVendorId;
    adapter->Release();
  }
  factory->Release();
  return amd;
}

// AMD's Direct3D 11 driver crashes under Impeller, so AMD adapters draw
// with Skia. MORNYE_IMPELLER=1 or 0 overrides the choice.
flutter::ImpellerSwitch ChosenImpellerSwitch() {
  wchar_t forced[8];
  const DWORD length =
      ::GetEnvironmentVariableW(L"MORNYE_IMPELLER", forced, 8);
  if (length == 1 && forced[0] == L'1') {
    return flutter::ImpellerSwitch::Enabled;
  }
  if (length == 1 && forced[0] == L'0') {
    return flutter::ImpellerSwitch::Disabled;
  }
  return DefaultAdapterIsAmd() ? flutter::ImpellerSwitch::Disabled
                               : flutter::ImpellerSwitch::Default;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  const std::vector<std::string> arguments = GetCommandLineArguments();
  if (arguments.size() == 1 && arguments[0] == kRemoveJumpListArgument) {
    if (SUCCEEDED(::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED))) {
      RemoveJumpList();
      ::CoUninitialize();
    }
    return EXIT_SUCCESS;
  }
  const auto action = AppActionArgument(arguments);

  // Single instance. A second launch (for example a spotiflac-cd:// callback from
  // the browser: the installer registers
  // `"spotiflac.exe" "%1"` under HKCU\Software\Classes\spotiflac-cd) hands its URL
  // to the running window with WM_COPYDATA, raises that window and exits.
  // The installer closes the app before it replaces files, so a
  // /RELAUNCH=1 start finds no instance.
  HANDLE instance_mutex =
      ::CreateMutexW(nullptr, TRUE, kSingleInstanceMutex);
  if (instance_mutex != nullptr && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    if (action) {
      ForwardActionToInstance(*action);
    } else {
      ForwardAudioToInstance();
      SendAppLinkToInstance();
    }
    ::CloseHandle(instance_mutex);
    return EXIT_SUCCESS;
  }

  ::SetCurrentProcessExplicitAppUserModelID(kAppUserModelId);
  if (!PrepareCdProfile()) return EXIT_FAILURE;

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  project.set_dart_entrypoint_arguments(arguments);
  project.set_impeller_switch(ChosenImpellerSwitch());

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 800);
  if (!window.Create(L"SpotiFLAC CD", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);
  window.RestorePlacement();
  window.OpenAudioFiles(arguments);
  if (action) window.RunAppAction(*action);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (instance_mutex != nullptr) {
    ::ReleaseMutex(instance_mutex);
    ::CloseHandle(instance_mutex);
  }
  return EXIT_SUCCESS;
}
