# SVG -> PNG для иконок уровней

Скрипт: `tmp_gen_icons.ps1`

## 1) Установить Inkscape

Windows (winget):

```powershell
winget install -e --id Inkscape.Inkscape
```

## 2) Запустить конвертацию

Из корня проекта:

```powershell
powershell -ExecutionPolicy Bypass -File .\tmp_gen_icons.ps1
```

По умолчанию:
- берёт SVG из `playx/assets/icons`
- конвертирует `level_*.svg`
- создаёт PNG в `playx/assets/icons_png`
- размеры: `100x100`, `200x200`, `300x300`

## 3) Кастомные параметры

```powershell
powershell -ExecutionPolicy Bypass -File .\tmp_gen_icons.ps1 `
  -InputDir "playx/assets/icons" `
  -OutputDir "playx/assets/icons_png" `
  -Pattern "level_*.svg" `
  -Sizes 128,256,512
```

## Почему этот путь стабильнее

PNG генерируется заранее одним рендер-движком (Inkscape), поэтому в приложении не будет расхождений от runtime-рендера SVG.
