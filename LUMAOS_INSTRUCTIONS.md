# LumaOS — где файлы и как получить/установить ISO

## Важно

Готового ISO пока нет: в этом проекте подготовлены **файлы сборки и настройки**. Сам ISO собирается в Linux. Так как у вас нет Ubuntu, рекомендуемый путь — собрать ISO через **GitHub Actions** (GitHub сам запустит Ubuntu и сделает ISO).

---

## 1. Где находятся все файлы

Корень проекта:

```text
C:\Users\Dima op\Documents\Проект по умолчанию\
```

### Основная папка LumaOS

```text
os-build\
```

Внутри:

| Путь | Что это |
|---|---|
| `os-build\README.md` | Краткое описание LumaOS и сохранение ISO |
| `os-build\scripts\build.sh` | Главный скрипт сборки ISO (запускается в Ubuntu/Linux) |
| `os-build\config\branding\` | Логотип, обои, `os-release` |
| `os-build\config\dconf\00-lumaos-defaults.conf` | Тема, цвета, обои, док-панель, избранные приложения, RU/EN |
| `os-build\config\packages\install.txt` | Список программ, которые будут установлены |
| `os-build\config\packages\remove.txt` | Список программ, которые будут удалены |
| `os-build\config\desktop-overrides\` | Переименованные пункты меню/приложений |
| `os-build\config\skel\Desktop\` | Ярлыки на рабочем столе: «Установить LumaOS», «О системе» |
| `os-build\installer\slides\` | Слайды/тексты брендинга установщика |
| `os-build\design-preview.html` | Превью дизайна в браузере |
| `os-build\preview\design-preview.png` | Картинка-превью дизайна |
| `os-build\out\` | Папка появится после сборки: там будет `lumaos-amd64.iso` |

### Автоматическая сборка ISO

```text
.github\workflows\build-iso.yml
```

Это workflow для GitHub Actions. Он запускает сборку ISO на сервере Ubuntu.

### Дополнительный помощник для Windows

```text
tools\build-lumaos.ps1
```

Не обязателен для сборки, просто подсказывает пути/действия.

### Архив со всеми нужными файлами

```text
LumaOS-build-files.zip
```

Внутри архива находятся `os-build\`, `.github\`, `tools\` и эта инструкция. Можно загрузить содержимое архива в новый GitHub-репозиторий.

---

## 2. Как получить ISO через GitHub Actions (рекомендуется)

### Шаг 1. Создайте репозиторий на GitHub

1. Зайдите на https://github.com.
2. Нажмите **New repository**.
3. Название, например: `LumaOS`.
4. Создайте пустой репозиторий.

### Шаг 2. Загрузите файлы

Нужно загрузить **в корень репозитория**:

```text
os-build\
.github\
tools\
LUMAOS_INSTRUCTIONS.md
```

Важно: папка `.github` скрытая. В Windows включите отображение скрытых файлов или просто распакуйте `LumaOS-build-files.zip` и загрузите содержимое архива.

Не загружайте в новый репозиторий папки Unity-проекта:

```text
Assets\
Library\
Temp\
Logs\
Packages\
ProjectSettings\
UserSettings\
Builds\
```

Они не нужны для LumaOS.

### Шаг 3. Запустите сборку

1. Откройте репозиторий на GitHub.
2. Перейдите во вкладку **Actions**.
3. Выберите workflow **Build LumaOS ISO**.
4. Нажмите **Run workflow** (если сборка не запустилась автоматически).
5. Дождитесь окончания — обычно 30–60 минут.

### Шаг 4. Скачайте ISO

1. Откройте завершённую сборку.
2. Внизу в разделе **Artifacts** скачайте `lumaos-iso`.
3. Распакуйте скачанный ZIP.
4. Внутри будет:

```text
lumaos-amd64.iso
lumaos-amd64.iso.sha256
```

`lumaos-amd64.iso` — готовый образ для записи на флешку.

---

## 3. Как записать ISO на флешку в Windows

Понадобится флешка **8 ГБ+** и программа Rufus.

1. Скачайте Rufus: https://rufus.ie/
2. Вставьте флешку.
3. Запустите Rufus.
4. Настройте:
   - **Device** — ваша флешка;
   - **Boot selection** — выберите `lumaos-amd64.iso`;
   - **Partition scheme** — `GPT` для современных ПК с UEFI; `MBR` только для старых ПК/BIOS;
   - **File system** — обычно `FAT32`.
5. Нажмите **Start**.
6. Дождитесь записи.

Всё содержимое флешки будет удалено — beforehand сохраните важные файлы.

---

## 4. Как установить LumaOS

1. Вставьте флешку в компьютер.
2. Перезагрузитесь.
3. Откройте меню загрузки:
   - часто клавиши `F12`, `F2`, `Del`, `Esc` — зависит от модели ПК/материнской платы;
   - выберите запись с флешки, например `UEFI: USB Flash`.
4. Загрузится live-сессия LumaOS.
5. На рабочем столе найдите ярлык:

```text
Установить LumaOS
```

6. Запустите установщик.
7. Язык установки должен быть русским.
8. Выберите диск и следуйте инструкциям на экране.

Внимание: при установке выбранный диск будет отформатирован. Сохраните важные данные заранее.

---

## 5. Как собрать ISO локально, если позже появится Ubuntu

На Ubuntu 22.04/24.04:

```bash
cd os-build
sudo bash scripts/build.sh
```

После сборки ISO будет здесь:

```text
os-build/out/lumaos-amd64.iso
os-build/out/lumaos-amd64.iso.sha256
```

На Windows этот скрипт запускать нельзя.

---

## 6. Что и где менять

### Обои и логотип

```text
os-build\config\branding\wallpaper.svg
os-build\config\branding\logo.svg
```

### Тема, цвета, док-панель, любимые приложения, раскладка

```text
os-build\config\dconf\00-lumaos-defaults.conf
```

### Список программ

Добавить программы:

```text
os-build\config\packages\install.txt
```

Удалить программы:

```text
os-build\config\packages\remove.txt
```

### Названия приложений в меню

```text
os-build\config\desktop-overrides\
```

### Ярлыки на рабочем столе

```text
os-build\config\skel\Desktop\
```

### Тексты/слайды установщика

```text
os-build\installer\slides\01-welcome.html
os-build\installer\slides\02-desktop.html
```

После изменения любого файла нужно заново собрать ISO: снова запустить GitHub Actions или выполнить `build.sh` на Ubuntu.

---

## 7. Частые проблемы

### В GitHub нет workflow **Build LumaOS ISO**

Проверьте, что файл лежит именно здесь:

```text
.github\workflows\build-iso.yml
```

И что папки `os-build` и `.github` загружены в корень репозитория, а не внутрь другой папки.

### Компьютер не загружается с флешки

Попробуйте:
- другую USB-флешку;
- другой USB-порт;
- в Rufus сменить `GPT` на `MBR` или наоборот;
- проверить меню загрузки: `F12`, `F2`, `Del`, `Esc`.

### Не вижу установщик на рабочем столе

В live-сессии откройте терминал и попробуйте:

```bash
ubiquity
```

или:

```bash
sudo ubiquity
```

---

## Кратко

1. Все файлы сборки: `os-build\`.
2. Автосборка ISO: `.github\workflows\build-iso.yml`.
3. Архив со всем нужным: `LumaOS-build-files.zip`.
4. Загрузить `os-build` + `.github` на GitHub → Actions → Run workflow → скачать `lumaos-amd64.iso`.
5. Записать ISO на флешку через Rufus → загрузиться с флешки → «Установить LumaOS».
