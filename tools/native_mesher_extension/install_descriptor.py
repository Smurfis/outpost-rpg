"""Generate a descriptor only for libraries actually built. Never commit outputs."""
from pathlib import Path

root = Path(__file__).resolve().parents[2]
addon = root / "addons" / "outpost_native_mesher"
entries = []
for platform, arch, filename in [
    ("windows", "x86_64", "outpost_mesher.windows.x86_64.dll"),
    ("linux", "x86_64", "liboutpost_mesher.linux.x86_64.so"),
    ("android", "arm64", "liboutpost_mesher.android.arm64.so"),
]:
    if (addon / "bin" / filename).is_file():
        entries.append(f'{platform}.{arch} = "res://addons/outpost_native_mesher/bin/{filename}"')
if not entries:
    raise SystemExit("No built native libraries found; descriptor not generated.")
(addon / "outpost_mesher.gdextension").write_text(
    '[configuration]\nentry_symbol = "outpost_mesher_init"\ncompatibility_minimum = "4.3"\nreloadable = false\n\n[libraries]\n'
    + "\n".join(entries) + "\n", encoding="utf-8")
print("Installed descriptor for: " + ", ".join(entries))
