$ErrorActionPreference = "Stop"

New-Item -ItemType Directory -Force -Path "build" | Out-Null

# 1. Assemble the shared terminal library
nasm -f win64 -g -F cv8 -I include/ src/term_api.asm -o build/term_api.obj

# 2. Assemble & link each game against term_api.obj
$games = @("2048", "minesweeper", "snake", "breakout", "menu", "pathfill")

foreach ($game in $games) {
    $srcFile = "src/$game.asm"
    if (Test-Path $srcFile) {
        Write-Host "Building $game.exe..." -ForegroundColor Cyan
        nasm -f win64 -g -F cv8 -I include/ $srcFile -o "build/$game.obj"
        gcc "build/$game.obj" "build/term_api.obj" -o "build/$game.exe" -nostdlib -lkernel32 "-Wl,-e,main"
    }
}
Write-Host "Done." -ForegroundColor Green