$ErrorActionPreference = "Stop"

$RootDir = Split-Path -Parent $PSScriptRoot
$VendorDir = Join-Path $RootDir "vendor\tinyasr"
$ModelsDir = Join-Path $RootDir "models"
$DistDir = Join-Path $RootDir "dist\Voicer-Windows"

Write-Host "==> Checking TinyASR source..."
if (-not (Test-Path (Join-Path $VendorDir "src"))) {
    New-Item -ItemType Directory -Force -Path (Join-Path $RootDir "vendor") | Out-Null
    git clone --depth 1 --filter=blob:none --no-checkout https://github.com/dkaraush/tinyasr.git $VendorDir
    Push-Location $VendorDir
    git sparse-checkout set --no-cone '/*' '!/web' '!/models' '!/assets' '!/test*'
    git checkout
    Pop-Location
}

Write-Host "==> Downloading TinyASR models (en-fa, fa, silero_vad, tinylid)..."
New-Item -ItemType Directory -Force -Path $ModelsDir | Out-Null
$BaseUrl = "https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models"
$Files = @("en-fa.tzf.gz", "fa.tzf.gz", "silero_vad.onnx.gz", "tinylid.bin.gz")

Add-Type -AssemblyName System.IO.Compression.FileSystem
foreach ($gz in $Files) {
    $outName = $gz -replace "\.gz$", ""
    $outPath = Join-Path $ModelsDir $outName
    $gzPath = Join-Path $ModelsDir $gz
    if (-not (Test-Path $outPath)) {
        if (-not (Test-Path $gzPath)) {
            Write-Host "    Downloading $gz..."
            Invoke-WebRequest -Uri "$BaseUrl/$gz" -OutFile $gzPath
        }
        Write-Host "    Decompressing $gz -> $outName..."
        $inStream = [System.IO.File]::OpenRead($gzPath)
        $gzipStream = New-Object System.IO.Compression.GZipStream($inStream, [System.IO.Compression.CompressionMode]::Decompress)
        $outStream = [System.IO.File]::Create($outPath)
        $gzipStream.CopyTo($outStream)
        $outStream.Close()
        $gzipStream.Close()
        $inStream.Close()
    }
}

Write-Host "==> Building Voicer for Windows (Release)..."
Push-Location (Join-Path $RootDir "windows")
cargo build --release
Pop-Location

Write-Host "==> Packaging portable Voicer-Windows folder..."
if (Test-Path $DistDir) { Remove-Item -Recurse -Force $DistDir }
New-Item -ItemType Directory -Force -Path (Join-Path $DistDir "models") | Out-Null
Copy-Item (Join-Path $RootDir "windows\target\release\voicer-windows.exe") (Join-Path $DistDir "Voicer.exe")
foreach ($m in @("en-fa.tzf", "fa.tzf", "silero_vad.onnx", "tinylid.bin")) {
    Copy-Item (Join-Path $ModelsDir $m) (Join-Path $DistDir "models\$m")
}

Write-Host "==> Done! Portable Windows build ready at: $DistDir"
