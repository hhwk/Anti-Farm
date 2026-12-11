# Anti-Farm Helper

Скрипт для Arizona RP под MoonLoader. Установите Anti-Farm-Helper.lua в папку moonloader. Модули Anti-Farm уже встроены в основной файл.

Для Windows нужны MoonLoader, SAMPFUNCS, mimgui, SAMP.Lua (samp.events), encoding, effil, fAwesome6_solid (вместе со шрифтом fAwesome6_2_0.ttf), vkeys и встроенные в LuaJIT модули ffi и bit. Библиотеки для Lua устанавливаются в moonloader/lib согласно инструкциям к каждой из них. Если Anti-Farm уже работал в игре, используйте существующую установку этих библиотек.

Источники зависимостей: [MoonLoader](https://blast.hk/threads/13305/), [SAMPFUNCS](https://blast.hk/threads/17/), [mimgui](https://github.com/THE-FYP/mimgui), [SAMP.Lua](https://github.com/THE-FYP/SAMP.Lua/releases), [effil](https://github.com/effil/effil).

Для отдельных функций скрипт при наличии загружает arizona-events, dkjson, memory, SAMemory, mimgui_hotkeys, mimgui_blur и библиотеки PieMenu. Ресурсы карты используются из установленной игры. Проигрывание звуков и отдельные изображения зависят от наличия соответствующих локальных ресурсов.

## Обновление

Команда /afhupdate сравнивает установленную версию с манифестом afh-update.json в ветке main. При наличии новой версии скрипт скачивает файл, проверяет SHA-256, заявленную версию и синтаксис Lua и показывает путь к подготовленному файлу. Для проверки скачивания текущей версии используйте /afhupdate stage. Чтобы установить подготовленное обновление, закройте игру, сохраните копию текущего Lua и замените его скачанным файлом под именем Anti-Farm-Helper.lua.

При публикации обновите AFH_UPDATE_VERSION и script_version в Lua, затем version и sha256 в манифесте. Хеш можно получить в PowerShell командой Get-FileHash -Algorithm SHA256 -LiteralPath Anti-Farm-Helper.lua. Публикуйте оба файла в одном коммите ветки main. Сохраните исходную кодировку Windows-1251 и переводы строк Lua при редактировании.
