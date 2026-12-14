# Локальный помощник сборки LumaOS (PowerShell, Windows)
# 1) Показывает, как запустить сборку через GitHub Actions (без локального Linux)
# 2) Может открыть страницуActions в браузере, если указан репозиторий

param(
  [string]$RepoUrl = ""
)

Write-Host "LumaOS helper"
Write-Host ""
Write-Host "Если у вас нет Ubuntu локально, собирайте ISO через GitHub Actions:"
Write-Host "1. Создайте репозиторий на GitHub и загрузите содержимое этого проекта."
Write-Host "2. Откройте вкладку Actions -> 'Build LumaOS ISO' -> Run workflow."
Write-Host "3. Скачайте артефакт lumaos-iso (внутри lumaos-amd64.iso)."
Write-Host ""

if ($RepoUrl) {
  $actionsUrl = $RepoUrl.TrimEnd('/') + "/actions/workflows/build-iso.yml"
  Write-Host "Открываем: $actionsUrl"
  Start-Process $actionsUrl
} else {
  Write-Host "Локальная сборка (если позже появится Ubuntu):"
  Write-Host "  sudo bash os-build/scripts/build.sh"
}
