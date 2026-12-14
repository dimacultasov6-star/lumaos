#Requires -Version 5.1
<#
.SYNOPSIS
    Проверяет имена файлов и папок в Assets на недопустимые символы.
.DESCRIPTION
    Unity и git плохо переносят кириллицу, пробелы и спецсимволы в путях ассетов.
    Скрипт находит такие имена и выводит список. Ничего не удаляет и не переименовывает.
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools/check-asset-names.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$assets = Join-Path $root 'Assets'

if (-not (Test-Path $assets)) {
    Write-Host "Папка Assets не найдена." -ForegroundColor Red
    exit 1
}

Write-Host "Проверка: $assets" -ForegroundColor Cyan

$items = Get-ChildItem -Path $assets -Recurse -Force -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -ne '.gitkeep' }

$bad = $items | Where-Object {
    $_.Name -match '[^\x20-\x7E]' -or
    $_.Name -match '\s' -or
    $_.Name -match '[^A-Za-z0-9._\-\s]'
}

if (-not $bad) {
    Write-Host "OK: проблемных имён нет." -ForegroundColor Green
    exit 0
}

Write-Host ""
Write-Host "Найдены недопустимые имена ($($bad.Count)):" -ForegroundColor Yellow
$bad | ForEach-Object {
    $relative = $_.FullName.Substring($assets.Length).TrimStart('\')
    Write-Host "  $relative"
}

Write-Host ""
Write-Host "Правило: только латиница, цифры, точка, дефис и подчёркивание. Без пробелов." -ForegroundColor Yellow
exit 1
