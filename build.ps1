# Builds Blood Bank on Windows.
#   .\build.ps1             build it into dist\
#   .\build.ps1 -Install    build it and run its installer
#   .\build.ps1 -Test       run the tests
#   .\build.ps1 -Shots      draw every screen to target\shots
param([switch]$Install, [switch]$Test, [switch]$Shots)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$version = [regex]::Match((Get-Content package.blood -Raw), '(?m)^ *version: "(.*)"').Groups[1].Value
if (-not (Select-String -Quiet -SimpleMatch "VERSION: str = `"$version`"" renew.blood)) { throw 'package.blood and renew.blood have different versions' }
$appId = [regex]::Match((Get-Content installer.iss -Raw), '(?m)^AppId=(\S+)').Groups[1].Value
if (-not (Select-String -Quiet -SimpleMatch "APP_ID: str = `"$appId`"" renew.blood)) { throw 'installer.iss and renew.blood have different ids' }
# Blood's own file names are so long that Windows refuses them inside a deep folder.
# It keeps one folder for each checkout, because Blood ties it to the first that uses it.
$key = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($PSScriptRoot.ToLower())), 0, 4) -replace '-'
$store = Join-Path $env:LOCALAPPDATA "Blood Bank\store\self-$key"
New-Item -ItemType Directory -Force $store | Out-Null

function Invoke-Blood {
    & blood @args
    if ($LASTEXITCODE) { throw "blood $($args[0]) failed" }
}

# Inno Setup makes the installer. Without it there's only the zip.
$inno = @("$env:LOCALAPPDATA\Programs", ${env:ProgramFiles(x86)}, $env:ProgramFiles) | ForEach-Object { "$_\Inno Setup 6\ISCC.exe" } | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($Install -and -not $inno) { throw 'the installer needs Inno Setup 6: winget install JRSoftware.InnoSetup' }

Invoke-Blood pkg fetch
if ($Test) { Invoke-Blood test --db $store; exit }
if ($Shots) {
    New-Item -ItemType Directory -Force target | Out-Null
    Invoke-Blood build bank.shots.main --db $store -o target\shots.exe
    & target\shots.exe
    exit $LASTEXITCODE
}

$app = Join-Path $PSScriptRoot 'dist\Blood Bank'
if (Test-Path $app) { Remove-Item -Recurse -Force $app }
New-Item -ItemType Directory -Force $app | Out-Null
$exe = Join-Path $app 'Blood Bank.exe'
Invoke-Blood build bank.main --release --db $store -o $exe
Copy-Item -Recurse assets\fonts (Join-Path $app 'fonts')
# Blood links to this, and a new Windows doesn't have it. Microsoft lets it be shipped next to a program.
$vs = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -prerelease -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
$runtime = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT\vcruntime140.dll" | Select-Object -Last 1
if (-not $runtime) { throw "can't find vcruntime140.dll in Visual Studio" }
Copy-Item $runtime $app

# The icon, stored in the program the way Windows looks for it: one picture for each size, and a list.
Add-Type -AssemblyName System.Drawing
Add-Type -Namespace Win -Name Res -MemberDefinition @'
[DllImport("kernel32", CharSet = CharSet.Unicode, SetLastError = true)] public static extern IntPtr BeginUpdateResource(string file, bool clear);
[DllImport("kernel32", SetLastError = true)] public static extern bool UpdateResource(IntPtr h, IntPtr type, IntPtr name, ushort lang, byte[] data, uint size);
[DllImport("kernel32", SetLastError = true)] public static extern bool EndUpdateResource(IntPtr h, bool discard);
'@
$art = [Drawing.Image]::FromFile((Join-Path $PSScriptRoot 'assets\icon.png'))
$list = New-Object IO.MemoryStream
$put = New-Object IO.BinaryWriter $list
$pictures = @()
$sizes = 16, 24, 32, 48, 256
$put.Write([uint16]0); $put.Write([uint16]1); $put.Write([uint16]$sizes.Count)
$into = [Win.Res]::BeginUpdateResource($exe, $false)
if ($into -eq [IntPtr]::Zero) { throw "can't add the icon to $exe" }
$id = 0
foreach ($size in $sizes) {
    $id++
    $small = New-Object Drawing.Bitmap $size, $size
    $draw = [Drawing.Graphics]::FromImage($small)
    $draw.InterpolationMode = 'HighQualityBicubic'
    # The Mac's icon has a margin that Windows icons don't.
    $draw.DrawImage($art, (New-Object Drawing.Rectangle 0, 0, $size, $size), 90, 90, 844, 844, 'Pixel')
    $png = New-Object IO.MemoryStream
    $small.Save($png, [Drawing.Imaging.ImageFormat]::Png)
    $bytes = $png.ToArray()
    $pictures += , $bytes
    $draw.Dispose(); $small.Dispose()
    if (-not [Win.Res]::UpdateResource($into, [IntPtr]3, [IntPtr]$id, 1033, $bytes, $bytes.Length)) { throw "can't add the icon to $exe" }
    $side = [byte]($size % 256)
    $put.Write($side); $put.Write($side); $put.Write([uint16]0); $put.Write([uint16]1); $put.Write([uint16]32)
    $put.Write([uint32]$bytes.Length); $put.Write([uint16]$id)
}
$art.Dispose()
$listed = $list.ToArray()
if (-not [Win.Res]::UpdateResource($into, [IntPtr]14, [IntPtr]1, 1033, $listed, $listed.Length)) { throw "can't add the icon to $exe" }
if (-not [Win.Res]::EndUpdateResource($into, $false)) { throw "can't add the icon to $exe" }
# The installer wants the same icon as a file, whose list says where each picture starts instead of its number.
New-Item -ItemType Directory -Force target | Out-Null
$file = New-Object IO.MemoryStream
$put = New-Object IO.BinaryWriter $file
$put.Write($listed, 0, 6)
$start = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $put.Write($listed, 6 + 14 * $i, 12)
    $put.Write([uint32]$start)
    $start += $pictures[$i].Length
}
foreach ($bytes in $pictures) { $put.Write($bytes, 0, $bytes.Length) }
[IO.File]::WriteAllBytes((Join-Path $PSScriptRoot 'target\icon.ico'), $file.ToArray())

# Blood always makes a console program and has no setting for it. This marks it as one with a window,
# so no console opens behind it: the subsystem, 92 bytes into the PE header, goes from 3 to 2.
$raw = [IO.File]::ReadAllBytes($exe)
$at = [BitConverter]::ToInt32($raw, 0x3c) + 92
if ($raw[$at] -ne 3) { throw "$exe isn't laid out as expected" }
$raw[$at] = 2
[IO.File]::WriteAllBytes($exe, $raw)

Compress-Archive -Force $app "dist\blood-bank-$version-windows-x64.zip"
"built $app"
if (-not $inno) { 'no installer was made, because Inno Setup 6 is missing: winget install JRSoftware.InnoSetup'; exit }
& $inno /Q "/DVersion=$version" installer.iss
if ($LASTEXITCODE) { throw "the installer couldn't be made" }
$setup = Join-Path $PSScriptRoot "dist\blood-bank-$version-windows-x64-setup.exe"
"built $setup"
if ($Install) {
    $ran = Start-Process $setup '/SILENT' -PassThru -Wait
    if ($ran.ExitCode) { throw "the installer ended with $($ran.ExitCode)" }
    'installed Blood Bank. it is in the Start menu.'
}
