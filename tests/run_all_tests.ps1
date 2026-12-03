$godot = "C:\Users\cesar\Downloads\Godot_v4.5.1-stable_mono_win64\Godot_v4.6-stable_mono_win64\Godot_v4.6-stable_mono_win64_console.exe"
$files = Get-ChildItem -Path "tests" -Filter "test_*.gd"

$failed = 0
foreach ($f in $files) {
    Write-Host ">>> Running $($f.Name)..." -ForegroundColor Cyan
    & $godot --headless --script $f.FullName
    if ($LASTEXITCODE -ne 0) {
        Write-Host "FAILED: $($f.Name)" -ForegroundColor Red
        $failed++
    }
}

if ($failed -eq 0) {
    Write-Host "`nAll test suites passed successfully!" -ForegroundColor Green
} else {
    Write-Host "`n$failed test suite(s) failed." -ForegroundColor Red
    exit 1
}
