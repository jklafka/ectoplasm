$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

function Expand-VerifiedArchive($url, $hash, $destination) {
    $zip = "$destination.zip"
    curl.exe -fsSL --retry 3 -o $zip $url
    if ((Get-FileHash $zip).Hash -ne $hash) { throw "Checksum mismatch for $url" }
    Expand-Archive $zip $destination
}

$version = (Select-String 'toolchain: "([^"]+)"' package.blood).Matches[0].Groups[1].Value
$archive = "blood-$version-windows-x86_64.zip"
$sum = (Select-String -SimpleMatch "  $archive" .github/blood.sha256).Line.Split(' ')[0]
Expand-VerifiedArchive "https://github.com/anomalyco/blood/releases/download/v$version/$archive" $sum "$env:RUNNER_TEMP/blood"
$env:PATH = "$env:RUNNER_TEMP/blood/bin;$env:PATH"
$env:BLOOD_CPU = 'x86-64'

New-Item -ItemType Directory -Force target | Out-Null
$sdl = '3.4.22'
Expand-VerifiedArchive "https://github.com/libsdl-org/SDL/releases/download/release-$sdl/SDL3-devel-$sdl-VC.zip" '8e2abf2c6a0d91593b1cc9af6da5368f916da7fc8defae1bb1921247ba30954b' 'target/sdk'
Move-Item "target/sdk/SDL3-$sdl" target/sdl3
$player = 'target/Ectoplasm'
New-Item -ItemType Directory $player | Out-Null
Copy-Item target/sdl3/lib/x64/SDL3.dll,assets/valley.bmp,assets/home.wav,LICENSE $player
Copy-Item target/sdl3/LICENSE.txt "$player/SDL-LICENSE.txt"
# Ship the redistributable runtime beside the executable for clean Windows installs.
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
$runtime = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT\vcruntime140.dll" |
    Sort-Object { $_.VersionInfo.FileVersionRaw } -Descending |
    Select-Object -First 1
if (!$runtime) { throw 'Missing x64 VC redistributable' }
Copy-Item $runtime.FullName $player
blood load .
blood build ectoplasm.main -o "$player/Ectoplasm.exe"
Compress-Archive $player target/Ectoplasm-windows-x64.zip

# Launch the extracted app with no arguments, as Explorer does.
Expand-Archive target/Ectoplasm-windows-x64.zip "$env:RUNNER_TEMP/player"
$env:SDL_VIDEO_DRIVER = 'dummy'
$env:SDL_AUDIO_DRIVER = 'dummy'
$env:SDL_RENDER_DRIVER = 'software'
$app = Start-Process "$env:RUNNER_TEMP/player/Ectoplasm/Ectoplasm.exe" -WorkingDirectory $env:RUNNER_TEMP -PassThru
if ($app.WaitForExit(5000)) { throw "Player exited early with code $($app.ExitCode)" }
$app.Kill()
