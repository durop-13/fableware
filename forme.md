скелет такой fableware/
├── loader/
│   ├── loader.luamenu       # сам лоадер (тот код, что ты показывал)
│   ├── main.lua             # СГЕНЕРИРОВАННЫЙ бандл (не править руками)
│   ├── main.lua.bak         # в .gitignore (создаётся локально у клиента)
│   └── main.sha256          # в .gitignore (тоже локально)
├── src/                     # исходники контента
│   ├── util.lua
│   ├── config.lua
│   ├── ui.lua
│   ├── features/
│   │   ├── aimbot.lua
│   │   └── esp.lua
│   └── bootstrap.lua        # последним: связывает модули
├── manifest.json            # в корне main-ветки
├── build.lua                # склейка src/* -> loader/main.lua + пересчёт sha256
├── .gitignore
├── LICENSE
└── README.md
