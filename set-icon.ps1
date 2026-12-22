$ErrorActionPreference = 'Stop'
$exe = Join-Path $PSScriptRoot 'YerDesk.exe'
$ico = Join-Path $PSScriptRoot 'yerdesk.ico'
if (!(Test-Path $exe)) { Write-Host 'Положите эти файлы в папку, где лежит YerDesk.exe'; exit 1 }
if (Get-Process YerDesk -ErrorAction SilentlyContinue) { Write-Host 'Сначала закройте YerDesk (и в трее тоже)'; exit 1 }
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
public static class Ico {
  delegate bool NameProc(IntPtr m, IntPtr type, IntPtr name, IntPtr p);
  delegate bool LangProc(IntPtr m, IntPtr type, IntPtr name, ushort lang, IntPtr p);
  [DllImport("kernel32", CharSet=CharSet.Unicode, SetLastError=true)] static extern IntPtr LoadLibraryEx(string f, IntPtr h, uint flags);
  [DllImport("kernel32")] static extern bool FreeLibrary(IntPtr h);
  [DllImport("kernel32", CharSet=CharSet.Unicode)] static extern bool EnumResourceNames(IntPtr m, IntPtr type, NameProc cb, IntPtr p);
  [DllImport("kernel32", CharSet=CharSet.Unicode)] static extern bool EnumResourceLanguages(IntPtr m, IntPtr type, IntPtr name, LangProc cb, IntPtr p);
  [DllImport("kernel32", CharSet=CharSet.Unicode, SetLastError=true)] static extern IntPtr BeginUpdateResource(string f, bool delete);
  [DllImport("kernel32", SetLastError=true)] static extern bool UpdateResource(IntPtr h, IntPtr type, IntPtr name, ushort lang, byte[] data, uint size);
  [DllImport("kernel32", CharSet=CharSet.Unicode, EntryPoint="UpdateResourceW", SetLastError=true)] static extern bool UpdateNamed(IntPtr h, IntPtr type, string name, ushort lang, byte[] data, uint size);
  [DllImport("kernel32", SetLastError=true)] static extern bool EndUpdateResource(IntPtr h, bool discard);

  public static void Set(string exe, string ico) {
    var names = new List<object>(); var langs = new List<ushort>();
    IntPtr m = LoadLibraryEx(exe, IntPtr.Zero, 2);
    if (m == IntPtr.Zero) throw new Win32Exception();
    EnumResourceNames(m, (IntPtr)14, (a, t, n, p) => {
      if (((long)n >> 16) == 0) names.Add((int)(long)n); else names.Add(Marshal.PtrToStringUni(n));
      EnumResourceLanguages(a, t, n, (a2, t2, n2, l, p2) => { if (!langs.Contains(l)) langs.Add(l); return true; }, IntPtr.Zero);
      return false;
    }, IntPtr.Zero);
    FreeLibrary(m);
    if (names.Count == 0) names.Add(1);
    if (langs.Count == 0) langs.Add(1033);

    byte[] f = File.ReadAllBytes(ico);
    int count = BitConverter.ToUInt16(f, 4);
    var group = new MemoryStream(); var w = new BinaryWriter(group);
    w.Write((ushort)0); w.Write((ushort)1); w.Write((ushort)count);
    IntPtr h = BeginUpdateResource(exe, false);
    if (h == IntPtr.Zero) throw new Win32Exception();
    for (int i = 0; i < count; i++) {
      int e = 6 + i * 16, size = BitConverter.ToInt32(f, e + 8), off = BitConverter.ToInt32(f, e + 12);
      var img = new byte[size]; Array.Copy(f, off, img, 0, size);
      int id = 101 + i;
      foreach (var l in langs)
        if (!UpdateResource(h, (IntPtr)3, (IntPtr)id, l, img, (uint)size)) throw new Win32Exception();
      w.Write(f, e, 12); w.Write((ushort)id);
    }
    var g = group.ToArray();
    foreach (var l in langs) {
      bool ok = names[0] is int ? UpdateResource(h, (IntPtr)14, (IntPtr)(int)names[0], l, g, (uint)g.Length)
                                : UpdateNamed(h, (IntPtr)14, (string)names[0], l, g, (uint)g.Length);
      if (!ok) throw new Win32Exception();
    }
    if (!EndUpdateResource(h, false)) throw new Win32Exception();
  }
}
'@
if (!(Test-Path "$exe.bak")) { Copy-Item $exe "$exe.bak" }
try { [Ico]::Set($exe, $ico); Write-Host 'Готово: новая иконка вставлена. Копия старого файла: YerDesk.exe.bak' }
catch { Copy-Item "$exe.bak" $exe -Force; Write-Host "Не получилось, exe восстановлен: $_" }
