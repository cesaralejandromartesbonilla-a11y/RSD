$godot = "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe"
$files = Get-ChildItem -Path "tests" -Filter "test_*.gd"

# Excluidos por depender de banderas experimentales de Ronda 6 guardadas en git stash
$excludedPhysical = @(
    "test_traction_diagnosis.gd",
    "test_velocity_envelope.gd"
)
$physicalFiles = Get-ChildItem -Path "tests\physical" -Filter "test_*.gd" | Where-Object {
    $excludedPhysical -notcontains $_.Name
}

$failed = 0
foreach ($f in $files) {
    Write-Host ">>> Running $($f.Name)..." -ForegroundColor Cyan
    $out = & $godot --headless --script $f.FullName 2>&1
    $code = $LASTEXITCODE
    $out | ForEach-Object { Write-Host $_ }
    $scriptErrs = $out | Select-String -Pattern "SCRIPT ERROR|Parse Error"
    if ($code -ne 0 -or $scriptErrs) {
        Write-Host "FAILED: $($f.Name) (exit=$code)" -ForegroundColor Red
        $failed++
    }
}

foreach ($f in $physicalFiles) {
    Write-Host ">>> Running physical/$($f.Name)..." -ForegroundColor Yellow
    & $godot --headless --script $f.FullName
    if ($LASTEXITCODE -ne 0) {
        Write-Host "FAILED: physical/$($f.Name)" -ForegroundColor Red
        $failed++
    }
}

if ($failed -eq 0) {
    Write-Host "`nAll test suites passed successfully!" -ForegroundColor Green
} else {
    Write-Host "`n$failed test suite(s) failed." -ForegroundColor Red
    exit 1
}
