<#
.SYNOPSIS
  Checks whether Local\iFruitCompanionFrame is actively publishing JPEG frames.
.DESCRIPTION
  Optionally sets asi_clients=1 briefly (simulating a connected iFruit Companion
  client) so a native phone_companion.rs publisher starts capturing, then
  samples seq/jpeg_len and verifies the JPEG SOI marker (FF D8).
#>
param(
    [int]$Seconds = 6,
    [switch]$SimulateClient
)

Add-Type @'
using System;
using System.Runtime.InteropServices;
namespace ShmCheck {
  public static class Native {
    [DllImport("kernel32.dll", CharSet=CharSet.Ansi)] public static extern IntPtr CreateFileMappingA(IntPtr h, IntPtr a, uint p, uint hi, uint lo, string name);
    [DllImport("kernel32.dll")] public static extern IntPtr MapViewOfFile(IntPtr h, uint access, uint hi, uint lo, uint bytes);
    [DllImport("kernel32.dll")] public static extern bool UnmapViewOfFile(IntPtr p);
    [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
  }
}
'@

$h = [ShmCheck.Native]::CreateFileMappingA([IntPtr]::new(-1), [IntPtr]::Zero, 0x04, 0, 2 * 1024 * 1024, 'Local\iFruitCompanionFrame')
if ($h -eq [IntPtr]::Zero) { Write-Host 'No Local\iFruitCompanionFrame mapping found (publisher not running).' -ForegroundColor Yellow; return }
$base = [ShmCheck.Native]::MapViewOfFile($h, 0x000F001F, 0, 0, 2 * 1024 * 1024)
if ($base -eq [IntPtr]::Zero) { throw 'MapViewOfFile failed' }
$magic = [System.Runtime.InteropServices.Marshal]::ReadInt32($base, 0)
$seq0 = [System.Runtime.InteropServices.Marshal]::ReadInt64($base, 8)
Write-Host ("magic=0x{0:X8} seq={1}" -f ([uint32]$magic), $seq0)
if ($magic -ne 0x49465231) { Write-Host 'Invalid magic (expected 0x49465231 / IFR1).' -ForegroundColor Red; return }

if ($SimulateClient) {
    [System.Runtime.InteropServices.Marshal]::WriteInt32($base, 16, 1)  # asi_clients
    Write-Host "Simulated 1 connected iFruit Companion client for $Seconds seconds..." -ForegroundColor Cyan
}
Start-Sleep -Seconds $Seconds
$seq1 = [System.Runtime.InteropServices.Marshal]::ReadInt64($base, 8)
$len = [System.Runtime.InteropServices.Marshal]::ReadInt32($base, 40)
$w = [System.Runtime.InteropServices.Marshal]::ReadInt32($base, 32)
$ht = [System.Runtime.InteropServices.Marshal]::ReadInt32($base, 36)
$vis = [System.Runtime.InteropServices.Marshal]::ReadInt32($base, 28)
$soi = @(0,0)
if ($len -ge 2) {
    $soi[0] = [System.Runtime.InteropServices.Marshal]::ReadByte($base, 64)
    $soi[1] = [System.Runtime.InteropServices.Marshal]::ReadByte($base, 65)
}
if ($SimulateClient) { [System.Runtime.InteropServices.Marshal]::WriteInt32($base, 16, 0) }
[void][ShmCheck.Native]::UnmapViewOfFile($base)
[void][ShmCheck.Native]::CloseHandle($h)

Write-Host ("seq_delta={0} width={1} height={2} jpeg_len={3} phone_visible={4} SOI={5:X2} {6:X2}" -f ($seq1 - $seq0), $w, $ht, $len, $vis, $soi[0], $soi[1])
if (($seq1 - $seq0) -ge 2 -and $len -gt 100 -and $soi[0] -eq 0xFF -and $soi[1] -eq 0xD8) {
    Write-Host 'PASS: live JPEG frames are being published to Local\iFruitCompanionFrame.' -ForegroundColor Green
} else {
    Write-Host 'NO NEW FRAMES detected (phone may not be open, or capture is not active).' -ForegroundColor Yellow
}
