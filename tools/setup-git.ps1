#Requires -Version 5.1
<#
.SYNOPSIS
    Настройка git и Git LFS для проекта Raut.
.DESCRIPTION
    - проверяет наличие git
    - инициализирует репозиторий (если нужно)
    - включает Git LFS
    - прописывает UnityYAMLMerge как merge-драйвер для сцен/префабов
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools/setup-git.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

function Write-Step([string]$text) {
    Write-Host ""
    Write-Host "== $text ==" -ForegroundColor Cyan
}

Write-Step "Проверка git"
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host "Git не найден." -ForegroundColor Red
    Write-Host "Установи: winget install --id Git.Git -e" -ForegroundColor Yellow
    Write-Host "После установки перезапусти терминал и запусти скрипт снова." -ForegroundColor Yellow
    exit 1
}
git --version

Write-Step "Инициализация репозитория"
if (-not (Test-Path (Join-Path $root '.git'))) {
    git init -b main | Out-Host
    Write-Host "Создан новый репозиторий (ветка main)." -ForegroundColor Green
}
else {
    Write-Host "Репозиторий уже существует." -ForegroundColor Green
}

Write-Step "Git LFS"
git lfs install --local | Out-Host

Write-Step "UnityYAMLMerge (умное слияние сцен)"
$candidates = @(
    'C:\Program Files\Unity\Hub\Editor\6000.6.12f1\Editor\Data\Tools\UnityYAMLMerge.exe'
)

$editorRoot = 'C:\Program Files\Unity\Hub\Editor'
if (Test-Path $editorRoot) {
    $candidates += Get-ChildItem $editorRoot -Directory |
        Sort-Object Name -Descending |
        ForEach-Object { Join-Path $_.FullName 'Editor\Data\Tools\UnityYAMLMerge.exe' }
}

$merge = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1

if ($merge) {
    git config merge.unityyamlmerge.name 'Unity SmartMerge'
    git config merge.unityyamlmerge.driver "`"$merge`" merge -p %O %A %B %A"
    Write-Host "OK: $merge" -ForegroundColor Green
}
else {
    Write-Host "UnityYAMLMerge.exe не найден." -ForegroundColor Yellow
    Write-Host "Файлы сцен будут сливаться обычным способом. Проверь установку Unity." -ForegroundColor Yellow
}

Write-Step "Настройки git"
git config core.autocrlf false
git config core.safecrlf false
git config lfs.locksverify true

Write-Step "Проверка .gitattributes"
$attributes = Join-Path $root '.gitattributes'
if (Test-Path $attributes) {
    Write-Host "OK: .gitattributes на месте." -ForegroundColor Green
}
else {
    Write-Host "ВНИМАНИЕ: .gitattributes не найден! LFS не будет работать." -ForegroundColor Red
}

Write-Step "Отслеживаемые LFS-шаблоны"
git lfs track | Out-Host

Write-Host ""
Write-Host "Готово." -ForegroundColor Green
Write-Host "Если файлы уже были добавлены в git до LFS, выполни:" -ForegroundColor Yellow
Write-Host "  git add --renormalize ." -ForegroundColor Yellow
Write-Host "  git commit -m `"chore: перевод бинарных файлов в Git LFS`"" -ForegroundColor Yellow
