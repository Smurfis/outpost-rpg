# Optional Outpost native mesher

Build on CI, not the low-disk playtest laptop by default. No native dependency is required for the normal game.

From repository root, for a developer with the appropriate compiler/toolchain:

```sh
git clone --depth 1 --branch godot-4.3-stable https://github.com/godotengine/godot-cpp.git tools/native_mesher_extension/godot-cpp
python -m pip install scons==4.8.1
scons -C tools/native_mesher_extension platform=linux arch=x86_64 target=template_release build_profile=build_profile.json -j2
python tools/native_mesher_extension/install_descriptor.py
```

Use platform=windows arch=x86_64 with MSVC, or platform=android arch=arm64 with ANDROID_NDK_ROOT pointing to NDK r28. Descriptor generated only after a library exists; never copy a descriptor without its matching binary. Import project in matching Godot editor (or headless editor import), then use `-NativeMesher` in desktop launcher. The GDScript fallback remains default even if the class is registered. Remove the generated add-on and reimport if the installed native binary is incompatible. On Android only experimental arm64 binary is built; export integration and real device testing are separate. Do not package the add-on into Alpha without approval.

CI artifacts contain the generated add-on for each platform only. No build is automatically downloaded or installed. Native library loading is not a security sandbox; only use trusted builds of this repository. 

Artifacts contain BUILD_INFO.txt, SHA256SUMS.txt and GODOT_CPP_LICENSE.md. Use the artifact from the same commit or a verified compatible revision. Keep the build profile in sync with any future native API classes.

For the pinned standalone Android NDK, pass `ANDROID_HOME= android_api_level=21` to SCons (as two arguments). Godot-cpp 4.3 otherwise prefers a hard-coded SDK NDK version over ANDROID_NDK_ROOT. The native extension uses an internal static C++ runtime; no C++ STL objects cross its Godot ABI boundary. CI rejects an unexpected libc++_shared dependency and verifies ELF alignment.
