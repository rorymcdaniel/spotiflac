#pragma once

#include <shlobj.h>

#include <filesystem>
#include <system_error>

// Called under the CD instance mutex before the engine, preferences, logger
// or SQLite can open a file. A directory rename commits the whole snapshot.
// Never merge into a restored profile or open the originals with SQLite.
inline bool PrepareCdProfile() {
  namespace fs = std::filesystem;
  PWSTR roaming = nullptr;
  if (FAILED(SHGetKnownFolderPath(FOLDERID_RoamingAppData, 0, nullptr,
                                  &roaming))) return false;
  const fs::path root = fs::path(roaming) / L"SpotiFLAC";
  CoTaskMemFree(roaming);
  const fs::path legacy = root / L"SpotiFLAC";
  const fs::path profile = root / L"SpotiFLAC CD";
  const fs::path stage = root / L".cd-560-import";
  for (;;) {
    std::error_code error;
    if (fs::exists(profile, error)) return true;
    if (!error && !fs::exists(legacy, error) && !error) return true;
    if (!error) {
      DWORD upgrade = 0, size = sizeof(upgrade);
      RegGetValueW(HKEY_CURRENT_USER, L"Software\\SpotiFLAC CD",
                   L"From527", RRF_RT_REG_DWORD, nullptr, &upgrade, &size);
      HKEY stock = nullptr;
      if (!upgrade || RegOpenKeyExW(HKEY_CURRENT_USER,
          L"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\"
          L"{AC323FF9-75C2-4AA6-B343-42C45A389323}_is1",
          0, KEY_READ, &stock) == ERROR_SUCCESS) {
        if (stock) RegCloseKey(stock);
        int choice = MessageBoxW(nullptr,
            L"Copy the existing SpotiFLAC library, settings and extensions "
            L"to SpotiFLAC CD? Choose No for a separate, empty library. "
            L"Your original profile and music will stay in place.",
            L"SpotiFLAC CD", MB_YESNOCANCEL | MB_ICONQUESTION);
        if (choice == IDCANCEL) return false;
        if (choice == IDNO) return fs::create_directories(profile, error);
      }
      // Exclude a concurrent launch of the old app throughout the copy.
      HANDLE old = CreateMutexW(nullptr, TRUE, L"Local\\com.spotiflac.app.instance");
      if (old && GetLastError() != ERROR_ALREADY_EXISTS) {
        // Only remove a stage created by us, never follow junctions.
        auto safe = [](const fs::path& path) {
          return !(GetFileAttributesW(path.c_str()) & FILE_ATTRIBUTE_REPARSE_POINT);
        };
        if (fs::exists(stage, error) && !error && safe(stage) &&
            fs::is_regular_file(stage / L".incomplete", error)) {
          fs::remove_all(stage, error);
        }
        if (!error && safe(legacy) && fs::create_directory(stage, error)) {
          HANDLE marker = CreateFileW((stage / L".incomplete").c_str(),
              GENERIC_WRITE, 0, nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
          if (marker != INVALID_HANDLE_VALUE) {
            CloseHandle(marker);
            // Copy database, WAL, SHM and rollback journals as a closed set.
            // Secure storage stays encrypted under the same Windows user.
            for (fs::recursive_directory_iterator it(legacy, error), end;
                 !error && it != end; it.increment(error)) {
              const auto& path = it->path();
              if (!safe(path)) {
                error = std::make_error_code(std::errc::invalid_argument);
                break;
              }
              const auto to = stage / path.lexically_relative(legacy);
              if (it->is_directory(error)) {
                fs::create_directory(to, error);
              } else if (!error) {
                fs::copy_file(path, to, error);
              }
              if (error) break;
            }
            if (!error) fs::rename(stage, profile, error);
            if (!error) {
              fs::remove(profile / L".incomplete", error);
              CloseHandle(old);
              return true;
            }
          }
        }
      }
      if (old) CloseHandle(old);
    }
    if (MessageBoxW(nullptr, L"Could not copy the old library. Close SpotiFLAC, "
        L"check free space and folder permissions, then retry. Cancel exits "
        L"without changing the original.", L"SpotiFLAC CD",
        MB_RETRYCANCEL | MB_ICONWARNING) != IDRETRY) return false;
  }
}
