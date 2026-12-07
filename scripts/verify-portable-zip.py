# VoiceDucker - Copyright (c) 2026 Umberto Giacobbi. MIT license.
"""Verify the shared framework, application payload and PE targets in a portable ZIP."""

import argparse
import json
from pathlib import Path
import struct
from zipfile import ZipFile


MACHINES = {"win-x64": 0x8664, "win-arm64": 0xAA64}
RUNTIME_BINARIES = {
    "coreclr.dll", "clrjit.dll", "hostfxr.dll", "hostpolicy.dll", "system.private.corelib.dll"
}
REQUIRED = {
    "VoiceDucker.exe", "VoiceDucker.dll", "VoiceDucker.deps.json", "VoiceDucker.runtimeconfig.json",
    "Microsoft.UI.Xaml.dll", "Microsoft.UI.Xaml.Controls.dll", "Microsoft.WindowsAppRuntime.dll",
    "Microsoft.Windows.SDK.NET.dll", "WinRT.Runtime.dll", "NAudio.Core.dll", "NAudio.Wasapi.dll",
    "System.Drawing.Common.dll", "README.md", "LICENSE", "third-party-notices/README.md",
}


def pe_machine(stream):
    header = stream.read(64)
    if len(header) != 64 or header[:2] != b"MZ":
        raise ValueError("missing DOS header")
    stream.seek(struct.unpack_from("<I", header, 60)[0])
    if stream.read(4) != b"PE\0\0":
        raise ValueError("missing PE signature")
    return struct.unpack("<H", stream.read(2))[0]


def verify(archive, runtime):
    entries = {entry.filename.replace("\\", "/").casefold(): entry for entry in archive.infolist()}
    for name in sorted(REQUIRED):
        entry = entries.get(name.casefold())
        if entry is None or entry.file_size == 0:
            raise ValueError(f"missing or empty package entry: {name}")
    bundled = sorted(name for name in entries if name.rsplit("/", 1)[-1] in RUNTIME_BINARIES)
    if bundled:
        raise ValueError(f"ZIP contains shared .NET runtime binaries: {', '.join(bundled)}")
    options = json.loads(archive.read(entries["voiceducker.runtimeconfig.json"]))["runtimeOptions"]
    frameworks = options.get("frameworks", [])
    if "framework" in options:
        frameworks = [*frameworks, options["framework"]]
    if ("includedFrameworks" in options or len(frameworks) != 1
            or frameworks[0]["name"] != "Microsoft.NETCore.App"
            or frameworks[0]["version"].split(".")[0] != "10"):
        raise ValueError(f"expected shared Microsoft.NETCore.App 10: {frameworks}")
    target = json.loads(archive.read(entries["voiceducker.deps.json"]))["runtimeTarget"]["name"]
    if target.rsplit("/", 1)[-1] != runtime:
        raise ValueError(f"unexpected target in VoiceDucker.deps.json: {target}")
    for name in ("VoiceDucker.exe", "Microsoft.UI.Xaml.dll"):
        with archive.open(entries[name.casefold()]) as stream:
            if pe_machine(stream) != MACHINES[runtime]:
                raise ValueError(f"{name} does not target {runtime}")
    print(f"Verified {runtime} ZIP: shared Microsoft.NETCore.App {frameworks[0]['version']}, "
          "architecture, WinUI, NAudio, notices and absence of shared runtime binaries.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("runtime", choices=MACHINES)
    args = parser.parse_args()
    with ZipFile(args.archive) as archive:
        verify(archive, args.runtime)
