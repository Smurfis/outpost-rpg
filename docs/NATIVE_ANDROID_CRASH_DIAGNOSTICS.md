# Native Android crash diagnostics (Native 04)

Device report: title and loading succeed; app disappears after world reveal. Native 04's Linux headless regression and signed ARM64 packaging passed, but that does not demonstrate an actual Android GL driver or native-extension runtime. Root cause remains unknown. Do not claim a fix based on packaging or reduce streaming again without measurements.

## Reproduce and collect
On the Windows development PC, install official Android SDK Platform Tools, enable USB debugging and authorize the cable. Reproduce the crash on Native 04, then immediately run `powershell -ExecutionPolicy Bypass -File .\tools\collect-native-android-crash.ps1 -Adb C:\platform-tools\adb.exe`. No uninstall, log clear, or data wipe. Send the resulting text after reviewing it. It collects Android 11 process exit reasons, Java/native crash records, app-specific startup/termination logs, memory snapshot and last durable checkpoint. If run-as is unavailable, the other evidence is still useful. Exit reason LOW_MEMORY indicates memory pressure; native SIGSEGV/SIGABRT requires the native stack; Java exception requires its cause; explicit EXIT_SELF calls require lifecycle investigation. Memory after exit is not peak memory. Do not infer cause from one missing line.

## Graphical gate
Separate Linux Xvfb/Mesa GL Compatibility test exercises actual title/adventure/loading flow, waits for all five gates and native collision, renders 30 seconds after reveal, captures frame and memory/draw call diagnostics. It does not emulate Adreno or Android ARM64, and is not a device pass. Keep the exact Native 04 APK available for reproduction. No new APK or gameplay changes in this increment. Preserve original and Native 04 saves.
