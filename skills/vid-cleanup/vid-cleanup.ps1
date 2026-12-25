<#
vid-cleanup.ps1 - clean up after a video is finished.

  -Action Scan     (default) list what would go. Changes nothing.
  -Action Clean    project images, video and sound go to the Recycle Bin.
                   Temp leftovers and caches are deleted for good.
  -Action Empty    after the user's yes: remove what this script put in the Recycle Bin.
                   With -All, empty the whole Recycle Bin.
  -Action Restore  put back what this script sent to the Recycle Bin.

From project folders only images, video and sound are ever taken. Nothing in the safe folder is
touched, except inside a configured Remotion app that sits in it.
#>
param(
  [ValidateSet('Scan','Clean','Empty','Restore')][string]$Action = 'Scan',
  [string]$Config,
  [string]$KeepList,
  [string]$TempRoot = $env:TEMP,
  [string]$RunsDir,
  [int]$RecentMinutes = 60,
  [long]$BinRoomBytes = -1,
  [switch]$All
)
$ErrorActionPreference = 'Stop'
if (-not $Config)   { $Config   = Join-Path $PSScriptRoot 'config.json' }
if (-not $KeepList) { $KeepList = Join-Path $PSScriptRoot 'keep.txt' }
if (-not $RunsDir)  { $RunsDir  = Join-Path $PSScriptRoot 'runs' }

$VideoExt = '.mp4','.mov','.webm','.mkv','.avi','.m4v'
$SoundExt = '.wav','.mp3','.m4a','.aac','.flac','.ogg','.opus'
$ImageExt = '.png','.jpg','.jpeg','.webp','.gif','.bmp','.tif','.tiff','.exr','.avif'
$AllExt   = $VideoExt + $SoundExt + $ImageExt
$SkipDirs     = '^(node_modules|\.git|\.claude)$'                              # tools: never entered
$KeepDirs     = '^(ideas?|logos?|brand(ing)?|fonts?|textures?|tex)$|icons?$'   # kept
$FinishedDirs = '^(out|output|final|exports?)$'                                # finished videos live here
$OnlyInTemp   = 'Found only inside a Temp bundle'
$BundleGroup  = 'Temp: Remotion bundles'
$TempGroups = [ordered]@{
  '^remotion-webpack-bundle-'           = $BundleGroup
  '^(remotion-v\d|react-motion-render)' = 'Temp: Remotion render leftovers'
  '^puppeteer_dev_chrome_profile-'      = 'Temp: render browser profiles'
  '^VideoPadCache$'                     = 'VideoPad cache'
}

if (-not ('VidClean' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Runtime.InteropServices;
public static class VidClean {
  [StructLayout(LayoutKind.Sequential)]
  struct Op { public IntPtr hwnd; public uint wFunc; public IntPtr pFrom; public IntPtr pTo; public ushort fFlags; public int aborted; public IntPtr maps; public IntPtr title; }
  [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHFileOperationW(ref Op op);

  // One file to the Recycle Bin, without dialogs. Returns 0 on success.
  public static int Recycle(string path) {
    Op op = new Op();
    op.wFunc = 3;        // delete
    op.fFlags = 0x0454;  // allow undo, no confirmation, silent, no error box
    op.pFrom = Marshal.StringToHGlobalUni(path + "\0\0");
    try { int r = SHFileOperationW(ref op); return op.aborted != 0 ? -1 : r; }
    finally { Marshal.FreeHGlobal(op.pFrom); }
  }

  // Delete a folder tree, best effort. A link is removed as a link and never followed
  // (.NET's own recursive delete stops half way on a junction).
  public static void Delete(string dir) {
    try {
      DirectoryInfo d = new DirectoryInfo(dir);
      if ((d.Attributes & FileAttributes.ReparsePoint) == 0) {
        foreach (FileSystemInfo i in d.GetFileSystemInfos()) {
          if (i is DirectoryInfo) { Delete(i.FullName); continue; }
          try { i.Attributes = FileAttributes.Normal; i.Delete(); } catch (Exception) { }
        }
      }
      d.Delete();
    } catch (Exception) { }
  }

  // { bytes, newest "new here" time in UTC ticks: file writes and folder creations }. Links are never followed.
  public static long[] Measure(string dir) {
    long[] r = new long[2];
    Walk(new DirectoryInfo(dir), r);
    return r;
  }
  static void Walk(DirectoryInfo d, long[] r) {
    if ((d.Attributes & FileAttributes.ReparsePoint) != 0) return;
    if (d.CreationTimeUtc.Ticks > r[1]) r[1] = d.CreationTimeUtc.Ticks;
    FileSystemInfo[] items;
    try { items = d.GetFileSystemInfos(); } catch (Exception) { return; }
    foreach (FileSystemInfo i in items) {
      DirectoryInfo sub = i as DirectoryInfo;
      if (sub != null) { Walk(sub, r); continue; }
      r[0] += ((FileInfo)i).Length;
      if (i.LastWriteTimeUtc.Ticks > r[1]) r[1] = i.LastWriteTimeUtc.Ticks;
    }
  }
}
'@
}

function Get-Full([string]$p) { [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($p)).TrimEnd('\') }
function Test-Under([string]$path, [string]$dir) { $path.StartsWith("$dir\", [StringComparison]::OrdinalIgnoreCase) }
function Format-Size([long]$b) { if ($b -ge 1GB) { '{0:N1} GB' -f ($b / 1GB) } else { '{0:N1} MB' -f ($b / 1MB) } }
function Get-Sum($rows) { $t = [long]0; foreach ($r in $rows) { $t += $r.Bytes }; $t }
function Get-Free { ([IO.DriveInfo]::new($env:SystemDrive)).AvailableFreeSpace }

# --- Recycle Bin
$Sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
function Get-BinEntries([string]$drive) {
  $dir = "$drive\`$Recycle.Bin\$Sid"
  if (-not [IO.Directory]::Exists($dir)) { return }
  foreach ($i in [IO.Directory]::GetFiles($dir, '$I*')) {
    try {
      $b = [IO.File]::ReadAllBytes($i)
      if ([BitConverter]::ToInt64($b, 0) -ge 2) { $path = [Text.Encoding]::Unicode.GetString($b, 28, ([BitConverter]::ToInt32($b, 24) - 1) * 2) }
      else { $path = [Text.Encoding]::Unicode.GetString($b, 24, 520).Split([char]0)[0] }
      [pscustomobject]@{
        Path  = $path
        Bytes = [BitConverter]::ToInt64($b, 8)
        When  = [DateTime]::FromFileTimeUtc([BitConverter]::ToInt64($b, 16))
        Info  = $i
        Data  = Join-Path $dir ('$R' + [IO.Path]::GetFileName($i).Substring(2))
      }
    } catch { }
  }
}
# Room left in the bin. Past it, Windows destroys files without asking, so Clean stops instead.
function Get-BinRoom([string]$drive) {
  if ($BinRoomBytes -ge 0) { return $BinRoomBytes }
  $vol = Get-CimInstance Win32_Volume -Filter "DriveLetter='$drive'"
  $guid = [regex]::Match("$($vol.DeviceID)", '\{[0-9a-fA-F\-]+\}').Value
  $set = Get-ItemProperty -LiteralPath "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\BitBucket\Volume\$guid" -ErrorAction SilentlyContinue
  if ($set.NukeOnDelete -eq 1) { return [long]0 }
  $cap = if ($set.MaxCapacity) { [long]$set.MaxCapacity * 1MB } else { [long]($vol.Capacity * 0.05) }
  [long][math]::Max([long]0, $cap - (Get-Sum (Get-BinEntries $drive)) - 1GB)
}
function Get-PendingRuns {
  if (-not [IO.Directory]::Exists($RunsDir)) { return }
  [IO.Directory]::GetDirectories($RunsDir) | Where-Object { Test-Path -LiteralPath "$_\bin.csv" }
}

# --- Empty and Restore need only the run records
if ($Action -eq 'Empty' -and $All) {
  try { Clear-RecycleBin -Force } catch { "Note: $($_.Exception.Message)" }
  "The whole Recycle Bin was emptied. Free space on $env:SystemDrive is now $(Format-Size (Get-Free))."
  return
}
if ($Action -eq 'Empty' -or $Action -eq 'Restore') {
  $runs = @(Get-PendingRuns)
  if (-not $runs.Count) { 'Nothing to do: this script has no files waiting in the Recycle Bin.'; return }
  $want = @($runs | ForEach-Object { Import-Csv -LiteralPath "$_\bin.csv" -Encoding UTF8 })
  $entries = @{}
  foreach ($drive in @($want | ForEach-Object { Split-Path -Qualifier $_.Path } | Select-Object -Unique)) {
    foreach ($e in (Get-BinEntries $drive | Sort-Object When)) { $entries[$e.Path] = $e }
  }
  $n = 0; $bytes = [long]0; $skipped = 0
  foreach ($w in $want) {
    $e = $entries[$w.Path]
    if (-not $e -or $e.When -lt [DateTime]::Parse($w.Since, $null, 'RoundtripKind').AddSeconds(-5)) { $skipped++; continue }
    try {
      if ($Action -eq 'Empty') {
        [IO.File]::SetAttributes($e.Data, 'Normal'); [IO.File]::Delete($e.Data)
      } else {
        if (Test-Path -LiteralPath $w.Path) { $skipped++; continue }
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($w.Path))
        [IO.File]::Move($e.Data, $w.Path)
      }
      [IO.File]::Delete($e.Info)
      $entries.Remove($w.Path); $n++; $bytes += $e.Bytes
    } catch { $skipped++ }
  }
  foreach ($r in $runs) { Rename-Item -LiteralPath "$r\bin.csv" -NewName 'bin-done.csv' }
  if ($Action -eq 'Empty') { "Removed $n files ($(Format-Size $bytes)) from the Recycle Bin; nothing else in it was touched. Free space on $env:SystemDrive is now $(Format-Size (Get-Free))." }
  else { "Put back $n files ($(Format-Size $bytes))." }
  if ($skipped) { "$skipped were no longer in the Recycle Bin, or already exist: left as they are." }
  return
}

# --- settings for Scan and Clean
if (-not (Test-Path -LiteralPath $Config)) { "STOPPED: no config file at $Config. Copy config.example.json there and fill it in."; return }
$cfg = Get-Content -LiteralPath $Config -Raw -Encoding UTF8 | ConvertFrom-Json
if (-not $cfg.projectsRoot -or -not $cfg.safeDir) { 'STOPPED: the config needs projectsRoot and safeDir.'; return }
$Root = Get-Full $cfg.projectsRoot
$Safe = Get-Full $cfg.safeDir
$Temp = Get-Full $TempRoot
$Remotion = @($cfg.remotionDirs | Where-Object { $_ } | ForEach-Object { Get-Full $_ })
$ToolDirs = @($cfg.keepFolders | Where-Object { $_ } | ForEach-Object { Join-Path $Root $_.TrimEnd('\') })
$Keeps = @()
if (Test-Path -LiteralPath $KeepList) { $Keeps = @(Get-Content -LiteralPath $KeepList -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') }) }
$bad = @()
if (-not [IO.Directory]::Exists($Root)) { $bad += "projectsRoot not found: $Root" }
if (-not [IO.Directory]::Exists($Safe)) { $bad += "safeDir not found: $Safe" }
if ($Root -eq $Safe -or (Test-Under $Root $Safe) -or (Test-Under $Safe $Root)) { $bad += 'projectsRoot must not be inside safeDir, or contain it' }
if ($Temp -eq $Safe -or (Test-Under $Temp $Safe)) { $bad += 'the Temp folder must not be inside safeDir' }
foreach ($r in $Remotion) {
  if (-not (Test-Path -LiteralPath "$r\package.json") -or (Get-Content -LiteralPath "$r\package.json" -Raw) -notmatch 'remotion') { $bad += "not a Remotion app: $r" }
}
if ($bad.Count) { "STOPPED: $($bad -join '; ')"; return }

# The one gate every removal passes.
function Assert-Allowed([string]$path) {
  $p = [IO.Path]::GetFullPath($path)
  foreach ($r in $Remotion) { if ((Test-Under $p "$r\public") -or $p -eq "$r\node_modules\.cache\webpack") { return } }
  if ($p -ne $Safe -and -not (Test-Under $p $Safe)) {
    if (Test-Under $p $Root) { return }
    if (Test-Under $p $Temp) {
      $top = $p.Substring($Temp.Length + 1).Split('\')[0]
      foreach ($pat in $TempGroups.Keys) { if ($top -match $pat) { return } }
    }
  }
  throw "REFUSED, not a place this script deletes from: $p"
}
function Get-Busy {
  foreach ($p in Get-CimInstance Win32_Process) {
    $n = "$($p.Name)"; $c = "$($p.CommandLine)"
    if ($n -match '^(ffmpeg|ffprobe|blender|videopad|remotion.*|compositor.*)\.exe$' -or
        ($n -match '^(node|bun|deno)\.exe$' -and $c -match '(remotion(-cli\.js|\.cmd)?["'']?\s+(render|still)\b)|([\\/ "]render[\w\-]*\.[cm]?[jt]s\b)') -or
        ($n -eq 'chrome-headless-shell.exe' -and $c -match 'puppeteer_dev_chrome_profile')) { "$n (pid $($p.ProcessId))" }
  }
}
function Get-Files([string]$root, [string[]]$exts, [string[]]$skip = @()) {
  $todo = New-Object System.Collections.Stack
  if ([IO.Directory]::Exists($root)) { $todo.Push($root) }
  while ($todo.Count) {
    try { $items = [IO.DirectoryInfo]::new([string]$todo.Pop()).GetFileSystemInfos() } catch { continue }
    foreach ($i in $items) {
      if ($i.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
      if ($i -is [IO.DirectoryInfo]) { if ($i.Name -notmatch $SkipDirs -and $skip -notcontains $i.FullName) { $todo.Push($i.FullName) } }
      elseif ($exts -contains $i.Extension.ToLower()) { $i }
    }
  }
}
$KeepHits = @{}
function Get-KeepReason([string]$full, [string]$rel) {
  $listed = $false
  foreach ($k in $Keeps) { if ($rel -eq $k -or $full -eq $k -or $rel -like $k -or $full -like $k) { $KeepHits[$k] = $true; $listed = $true } }
  $basic = 'logos, ideas, icons, fonts, textures'
  if ([IO.Path]::GetFileName($rel) -match 'logo') { return $basic }
  $dir = [IO.Path]::GetDirectoryName($rel)
  if ($dir) { foreach ($d in $dir.Split('\')) { if ($d -match $KeepDirs) { return $basic } } }
  if ($listed) { return 'on the keep list' }
}

# --- copies: a file index by length, compared by content only when lengths match
$Md5 = [Security.Cryptography.MD5]::Create()
$Prints = @{}
function Get-Print([string]$path) {
  if (-not $Prints.ContainsKey($path)) {
    $fs = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    try {
      $n = [int][math]::Min(65536, $fs.Length); $buf = New-Object byte[] ($n * 2)
      [void]$fs.Read($buf, 0, $n); [void]$fs.Seek(-$n, [IO.SeekOrigin]::End); [void]$fs.Read($buf, $n, $n)
      $Prints[$path] = [BitConverter]::ToString($Md5.ComputeHash($buf))
    } finally { $fs.Dispose() }
  }
  $Prints[$path]
}
function Add-Index([hashtable]$index, [long]$len, [string]$path) {
  if (-not $index.ContainsKey($len)) { $index[$len] = New-Object System.Collections.ArrayList }
  [void]$index[$len].Add($path)
}
function Test-Copy([hashtable]$index, [long]$len, [string]$path, [scriptblock]$hash) {
  if (-not $index.ContainsKey($len)) { return $false }
  $mine = & $hash $path
  foreach ($other in $index[$len]) { if ($other -ne $path -and (& $hash $other) -eq $mine) { return $true } }
  $false
}

# --- what goes
function New-Row([string]$what, [string]$path, [long]$bytes, $why) { [pscustomobject]@{ What = $what; Path = $path; Bytes = $bytes; Why = $why; Now = $null } }
function Get-Plan {
  $media  = New-Object System.Collections.ArrayList   # real files: to the Recycle Bin
  $caches = New-Object System.Collections.ArrayList   # rebuildable folders: deleted for good
  $left   = New-Object System.Collections.ArrayList   # not removed, and why
  $cut = (Get-Date).AddMinutes(-$RecentMinutes)
  $recent = 'written in the last hour'

  # 1. project folders
  $finished = @{}
  foreach ($f in Get-Files $Safe $VideoExt $Remotion) { Add-Index $finished $f.Length $f.FullName }
  $projectFiles = @(Get-Files $Root $AllExt ($ToolDirs + @($Remotion | ForEach-Object { "$_\public" })))
  foreach ($f in $projectFiles) {
    $rel = $f.FullName.Substring($Root.Length + 1)
    $why = Get-KeepReason $f.FullName $rel
    if (-not $why -and $f.LastWriteTime -gt $cut) { $why = $recent }
    if (-not $why -and $VideoExt -contains $f.Extension.ToLower()) {
      $dir = [IO.Path]::GetDirectoryName($rel)
      if ($dir -and @($dir.Split('\') -match $FinishedDirs).Count -and
          -not (Test-Copy $finished $f.Length $f.FullName { param($x) (Get-FileHash -LiteralPath $x).Hash })) { $why = 'finished video with no copy in the safe folder' }
    }
    $what = if ($rel.Contains('\')) { 'Project: ' + $rel.Split('\')[0] } else { 'Project: loose files' }
    $row = New-Row $what $f.FullName $f.Length $why
    if ($why) { [void]$left.Add($row) } else { [void]$media.Add($row) }
  }

  # 2. past videos' clips inside the Remotion apps
  foreach ($r in $Remotion) {
    foreach ($f in Get-Files "$r\public" ($VideoExt + $SoundExt)) {
      $why = Get-KeepReason $f.FullName $f.FullName.Substring("$r\public".Length + 1)
      if (-not $why -and $f.LastWriteTime -gt $cut) { $why = $recent }
      $row = New-Row 'Remotion app: past clips in public' $f.FullName $f.Length $why
      if ($why) { [void]$left.Add($row) } else { [void]$media.Add($row) }
    }
  }

  # 3. Temp leftovers and caches
  $folders = New-Object System.Collections.ArrayList
  foreach ($d in [IO.DirectoryInfo]::new($Temp).GetDirectories()) {
    if ($d.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
    foreach ($pat in $TempGroups.Keys) { if ($d.Name -match $pat) { [void]$folders.Add((New-Row $TempGroups[$pat] $d.FullName 0 $null)); break } }
  }
  foreach ($r in $Remotion) {
    $cache = "$r\node_modules\.cache\webpack"
    if ([IO.Directory]::Exists($cache)) { [void]$folders.Add((New-Row 'Remotion app: webpack cache' $cache 0 $null)) }
  }
  foreach ($c in $folders) {
    $m = [VidClean]::Measure($c.Path)
    $c.Bytes = $m[0]
    if ([DateTime]::new($m[1], [DateTimeKind]::Utc) -gt $cut.ToUniversalTime()) { $c.Why = $recent; [void]$left.Add($c) }
    else { [void]$caches.Add($c) }
  }

  # 4. a media file that exists only inside a Temp bundle is a real file: it goes to the bin, not away
  $copies = @{}
  foreach ($f in $projectFiles) { Add-Index $copies $f.Length $f.FullName }
  foreach ($r in $Remotion) { foreach ($f in Get-Files "$r\public" $AllExt) { Add-Index $copies $f.Length $f.FullName } }
  foreach ($f in Get-Files $Safe $AllExt $Remotion) { Add-Index $copies $f.Length $f.FullName }
  foreach ($e in Get-BinEntries (Split-Path -Qualifier $Temp)) { if ([IO.File]::Exists($e.Data)) { Add-Index $copies $e.Bytes $e.Data } }
  foreach ($c in $caches) {
    $public = "$($c.Path)\public"
    if ($c.What -ne $BundleGroup -or -not [IO.Directory]::Exists($public)) { continue }
    if ([IO.File]::GetAttributes($public) -band [IO.FileAttributes]::ReparsePoint) { continue }
    foreach ($f in Get-Files $public $AllExt) {
      if (Test-Copy $copies $f.Length $f.FullName { param($x) Get-Print $x }) { continue }
      Add-Index $copies $f.Length $f.FullName
      [void]$media.Add((New-Row $OnlyInTemp $f.FullName $f.Length $null))
    }
  }
  @{ Media = $media; Caches = $caches; Left = $left }
}

# --- report
function Write-Table($rows) {
  '| What | Items | Size | Where |'
  '|---|---:|---:|---|'
  foreach ($g in @($rows | Group-Object What, Now)) {
    '| {0} | {1:N0} | {2} | {3} |' -f $g.Group[0].What, $g.Count, (Format-Size (Get-Sum $g.Group)), $g.Group[0].Now
  }
}
function Write-Left($rows) {
  if (-not @($rows).Count) { return }
  ''
  'Not removed:'
  foreach ($g in @($rows | Group-Object Why)) {
    '- {0}: {1:N0} ({2})' -f $g.Name, $g.Count, (Format-Size (Get-Sum $g.Group))
    if ($g.Name -notmatch '^(on the keep list|logos)') { $g.Group | Select-Object -First 10 | ForEach-Object { '    ' + $_.Path } }
  }
}
function Write-DeadKeeps {
  $dead = @($Keeps | Where-Object { -not $KeepHits.ContainsKey($_) })
  if ($dead.Count) { ''; 'keep.txt lines that match no file: ' + ($dead -join ' | ') }
}

$busy = @(Get-Busy)
if ($Action -eq 'Clean' -and $busy.Count) { "STOPPED: something is rendering or VideoPad is open: $($busy -join ', '). Nothing was changed."; return }
$plan = Get-Plan
$media = @($plan.Media); $caches = @($plan.Caches); $left = @($plan.Left)
$drive = Split-Path -Qualifier $Root

if ($Action -eq 'Scan') {
  foreach ($r in $media) { $r.Now = 'Recycle Bin' }
  foreach ($r in $caches) { $r.Now = 'deleted for good' }
  Write-Table ($media + $caches)
  ''
  "To the Recycle Bin: $(Format-Size (Get-Sum $media)) (room there: $(Format-Size (Get-BinRoom $drive))). Deleted for good: $(Format-Size (Get-Sum $caches))."
  Write-Left $left
  Write-DeadKeeps
  ''
  'Projects with images, video or sound: ' + ((@($media + $left) | Where-Object { $_.What -like 'Project: *' } | ForEach-Object { $_.What.Substring(9) } | Sort-Object -Unique) -join '; ')
  if ($busy.Count) { "Busy right now, so Clean would stop: $($busy -join ', ')" }
  return
}

# --- Clean
foreach ($g in @($media | Group-Object { Split-Path -Qualifier $_.Path })) {
  $need = Get-Sum $g.Group; $room = Get-BinRoom $g.Name
  if ($need -gt $room) { "STOPPED: this needs $(Format-Size $need) in the Recycle Bin on $($g.Name), and only $(Format-Size $room) is free under the bin's size limit. Nothing was changed."; return }
}
foreach ($r in ($media + $caches)) { Assert-Allowed $r.Path }
$before = @(Get-BinEntries $drive)
$run = Join-Path $RunsDir (Get-Date -Format 'yyyy-MM-dd_HHmmss_fff')
[void][IO.Directory]::CreateDirectory($run)
$start = (Get-Date).ToUniversalTime()
# written before anything moves, so Restore works even if this run is interrupted
if ($media.Count) { $media | Select-Object Path, Bytes, @{ n = 'Since'; e = { $start.ToString('o') } } | Export-Csv -LiteralPath "$run\bin.csv" -NoTypeInformation -Encoding UTF8 }

foreach ($r in $media) {
  try { $ok = ([VidClean]::Recycle($r.Path) -eq 0) -and -not [IO.File]::Exists($r.Path) } catch { $ok = $false }
  $r.Now = if ($ok) { 'Recycle Bin' } else { 'NOT removed (in use?)' }
}
$failed = @($media | Where-Object { $_.Now -ne 'Recycle Bin' } | ForEach-Object { $_.Path })
foreach ($c in $caches) {
  if (@($failed | Where-Object { Test-Under $_ $c.Path }).Count) { $c.Now = 'kept: holds a file that could not be saved'; continue }
  [VidClean]::Delete($c.Path)
  $c.Now = if ([IO.Directory]::Exists($c.Path)) { 'partly left (in use)' } else { 'deleted for good' }
}

$moved = @($media | Where-Object { $_.Now -eq 'Recycle Bin' })
$inBin = @{}
foreach ($d in @($moved | ForEach-Object { Split-Path -Qualifier $_.Path } | Select-Object -Unique)) {
  foreach ($e in Get-BinEntries $d) { if ($e.When -ge $start.AddSeconds(-5)) { $inBin[$e.Path] = $true } }
}
$lost = @($moved | Where-Object { -not $inBin.ContainsKey($_.Path) })
$waiting = @(Get-PendingRuns | ForEach-Object { Import-Csv -LiteralPath "$_\bin.csv" -Encoding UTF8 })

Write-Table ($media + $caches)
''
"Deleted for good (temp and caches): $(Format-Size (Get-Sum @($caches | Where-Object { $_.Now -eq 'deleted for good' })))."
"Moved to the Recycle Bin (project files): $($moved.Count) files, $(Format-Size (Get-Sum $moved))."
if ($lost.Count) { "WARNING: $($lost.Count) of them cannot be found in the Recycle Bin." } elseif ($moved.Count) { 'Checked: every one of them is in the Recycle Bin.' }
"Waiting in the Recycle Bin from this script, to empty on your yes: $($waiting.Count) files, $(Format-Size (Get-Sum $waiting))."
"Already in the Recycle Bin before this run: $($before.Count) items, $(Format-Size (Get-Sum $before))."
"Free space on $env:SystemDrive is now $(Format-Size (Get-Free))."
Write-Left $left
Write-DeadKeeps