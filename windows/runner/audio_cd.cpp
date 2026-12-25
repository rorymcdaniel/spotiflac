// Standalone so IMAPI can hold the recorder and block during WriteMedia
// without blocking Flutter's platform thread. stdout is UTF-8, one drive per
// line.
#include <imapi2.h>
#include <shlwapi.h>
#include <windows.h>
#include <wrl/client.h>

#include <cstdio>
#include <cwchar>
#include <string>

using Microsoft::WRL::ComPtr;

namespace {
// Both values are measured by IMAPI in CD sectors including the layout.
// An unreadable or zero capacity must never be treated as unlimited.
constexpr bool FitsDisc(LONG required, LONG capacity) {
  return required > 0 && required <= capacity;
}
static_assert(FitsDisc(333000, 333000));
static_assert(!FitsDisc(333001, 333000));
static_assert(!FitsDisc(300, 0));
static_assert(!FitsDisc(0, 360000));

struct Failure {
  const char* message;
  HRESULT code;
};

void Check(HRESULT hr, const char* message) {
  if (FAILED(hr)) throw Failure{message, hr};
}

struct Bstr {
  BSTR value = nullptr;
  ~Bstr() { SysFreeString(value); }
};

template <typename Class, typename Interface>
ComPtr<Interface> Create() {
  ComPtr<Interface> object;
  Check(CoCreateInstance(__uuidof(Class), nullptr, CLSCTX_INPROC_SERVER,
                         IID_PPV_ARGS(object.GetAddressOf())),
        "Could not start Windows disc recording.");
  return object;
}

std::string Utf8(const std::wstring& value) {
  const int length = static_cast<int>(value.size());
  const int size = WideCharToMultiByte(CP_UTF8, 0, value.data(), length,
                                       nullptr, 0, nullptr, nullptr);
  std::string bytes(size, '\0');
  WideCharToMultiByte(CP_UTF8, 0, value.data(), length, bytes.data(), size,
                      nullptr, nullptr);
  return bytes;
}

std::wstring DriveLabel(IDiscRecorder2* recorder, LONG index) {
  Bstr product;
  recorder->get_ProductId(&product.value);
  std::wstring label = product.value ? product.value : L"CD recorder";
  SAFEARRAY* paths = nullptr;
  VARIANT path;
  VariantInit(&path);
  LONG first = 0;
  if (SUCCEEDED(recorder->get_VolumePathNames(&paths)) && paths &&
      SUCCEEDED(SafeArrayGetLBound(paths, 1, &first)) &&
      SUCCEEDED(SafeArrayGetElement(paths, &first, &path)) &&
      path.vt == VT_BSTR && path.bstrVal) {
    label = std::wstring(path.bstrVal) + L"  " + label;
  } else {
    label += L" (" + std::to_wstring(index + 1) + L")";
  }
  VariantClear(&path);
  if (paths) SafeArrayDestroy(paths);
  return label;
}

void ListDrives() {
  auto master = Create<MsftDiscMaster2, IDiscMaster2>();
  auto writer = Create<MsftDiscFormat2RawCD, IDiscFormat2RawCD>();
  LONG count = 0;
  Check(master->get_Count(&count), "Could not list CD recorders.");
  for (LONG i = 0; i < count; ++i) {
    Bstr id;
    auto recorder = Create<MsftDiscRecorder2, IDiscRecorder2>();
    VARIANT_BOOL supported = VARIANT_FALSE;
    if (SUCCEEDED(master->get_Item(i, &id.value)) &&
        SUCCEEDED(recorder->InitializeDiscRecorder(id.value)) &&
        SUCCEEDED(writer->IsRecorderSupported(recorder.Get(), &supported)) &&
        supported == VARIANT_TRUE) {
      std::printf("%s\t%s\n", Utf8(id.value).c_str(),
                  Utf8(DriveLabel(recorder.Get(), i)).c_str());
    }
  }
}

void Burn(const wchar_t* device, const std::wstring& directory, int count,
          wchar_t** names) {
  auto recorder = Create<MsftDiscRecorder2, IDiscRecorder2>();
  Bstr id{SysAllocString(device)};
  Check(recorder->InitializeDiscRecorder(id.value),
        "Reconnect the CD recorder.");
  auto writer = Create<MsftDiscFormat2RawCD, IDiscFormat2RawCD>();
  Bstr client{SysAllocString(L"SpotiFLAC")};
  Check(writer->put_ClientName(client.value), "Could not identify the writer.");
  Check(writer->put_Recorder(recorder.Get()),
        "Could not open the CD recorder.");

  // PrepareMedia exclusively locks the selected drive and requires blank
  // CD-R/RW.
  Check(writer->PrepareMedia(),
        "Insert a blank CD-R or CD-RW in the selected recorder.");
  try {
    auto image = Create<MsftRawCDImageCreator, IRawCDImageCreator>();
    HRESULT sectorResult = E_FAIL;
    for (auto type : {IMAPI_FORMAT2_RAW_CD_SUBCODE_IS_RAW,
                      IMAPI_FORMAT2_RAW_CD_SUBCODE_IS_COOKED,
                      IMAPI_FORMAT2_RAW_CD_SUBCODE_PQ_ONLY}) {
      sectorResult = writer->put_RequestedSectorType(type);
      if (SUCCEEDED(sectorResult)) {
        Check(image->put_ResultingImageType(type),
              "Could not set the audio CD format.");
        break;
      }
    }
    Check(sectorResult, "The recorder does not support this audio CD format.");

    for (int i = 0; i < count; ++i) {
      const std::wstring path = directory + L"\\" + names[i];
      ComPtr<IStream> pcm;
      Check(SHCreateStreamOnFileEx(path.c_str(),
                                   STGM_READ | STGM_SHARE_DENY_WRITE,
                                   FILE_ATTRIBUTE_NORMAL, FALSE, nullptr, &pcm),
            "Could not open the prepared audio.");
      LONG track = 0;
      Check(image->AddTrack(IMAPI_CD_SECTOR_AUDIO, pcm.Get(), &track),
            "Could not add the prepared track to the audio CD.");
    }
    LONG required = 0, capacity = 0;
    Check(image->get_StartOfLeadout(&required),
          "Could not measure the audio CD.");
    Check(writer->get_LastPossibleStartOfLeadout(&capacity),
          "Could not read disc capacity.");
    if (!FitsDisc(required, capacity))
      throw Failure{"The tracks exceed the capacity of this CD.", S_OK};

    ComPtr<IStream> sectors;
    Check(image->CreateResultImage(&sectors),
          "Could not assemble the audio CD.");
    SetThreadExecutionState(ES_CONTINUOUS | ES_SYSTEM_REQUIRED);
    Check(writer->WriteMedia(sectors.Get()),
          "Windows could not finish writing the audio CD.");
  } catch (...) {
    writer->ReleaseMedia();
    throw;
  }
  Check(writer->ReleaseMedia(),
        "The CD was written. Windows could not release the recorder.");
}
}  // namespace

int wmain(int argc, wchar_t** argv) {
  const HRESULT init = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  int result = 0;
  try {
    Check(init, "Could not initialize Windows disc recording.");
    if (argc == 2 && std::wcscmp(argv[1], L"list") == 0) {
      ListDrives();
    } else if (argc >= 5 && argc <= 103 && std::wcscmp(argv[1], L"burn") == 0) {
      Burn(argv[2], argv[3], argc - 4, argv + 4);
    } else {
      throw Failure{
          "Expected list or burn <recorder> <folder> <1-99 PCM tracks>.", S_OK};
    }
  } catch (const Failure& e) {
    std::fprintf(stderr, "%s", e.message);
    if (FAILED(e.code))
      std::fprintf(stderr, " (0x%08lX)", static_cast<unsigned long>(e.code));
    std::fputc('\n', stderr);
    result = 1;
  }
  if (SUCCEEDED(init)) CoUninitialize();
  return result;
}
