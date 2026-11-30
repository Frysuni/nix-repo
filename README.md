# nix-repo

Готовые пакеты для NixOS и Home Manager на `x86_64-linux`. Версии каталогов закрепляются через обычный `flake.lock`. [Страница статусов](https://frysuni.github.io/nix-repo/) · [Actions](https://github.com/Frysuni/nix-repo/actions)

| Пакет | У нас | Upstream |
| --- | --- | --- |
 | `codex-chatgpt-web` | [![Published](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fcodex-chatgpt-web.json)](https://frysuni.github.io/nix-repo/) | [![Upstream](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fcodex-chatgpt-web-upstream.json)](https://github.com/miuuyy/codex-chatgpt-web) |
 | `strata` | [![Published](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fstrata.json)](https://frysuni.github.io/nix-repo/) | [![Upstream](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fstrata-upstream.json)](https://github.com/lgse/strata) |
 | `serena` | [![Published](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fserena.json)](https://frysuni.github.io/nix-repo/) | [![Upstream](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fserena-upstream.json)](https://github.com/oraios/serena) |
 | `codebase-memory-mcp` | [![Published](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fcodebase-memory-mcp.json)](https://frysuni.github.io/nix-repo/) | [![Upstream](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fcodebase-memory-mcp-upstream.json)](https://github.com/DeusData/codebase-memory-mcp) |
 | `codex-switch` | [![Published](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fcodex-switch.json)](https://frysuni.github.io/nix-repo/) | [![Upstream](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fcodex-switch-upstream.json)](https://github.com/xjoker/codex-switch) |
 | `onlinefix-linux-launcher` | [![Published](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fonlinefix-linux-launcher.json)](https://frysuni.github.io/nix-repo/) | [![Upstream](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fonlinefix-linux-launcher-upstream.json)](https://github.com/ZzEdovec/onlinefix-linux) |
 | `faf-client-bin` | [![Published](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Ffaf-client-bin.json)](https://frysuni.github.io/nix-repo/) | [![Upstream](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Ffaf-client-bin-upstream.json)](https://github.com/FAForever/downlords-faf-client) |
 | `proton-cachyos` | [![Published](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fproton-cachyos.json)](https://frysuni.github.io/nix-repo/) | [![Upstream](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fproton-cachyos-upstream.json)](https://github.com/CachyOS/proton-cachyos) |
 | `proton-cachyos-nightly` | [![Published](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fproton-cachyos-nightly.json)](https://frysuni.github.io/nix-repo/) | [![Upstream](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FFrysuni%2Fnix-repo%2Fgh-pages%2Fbadges%2Fproton-cachyos-nightly-upstream.json)](https://github.com/CachyOS/proton-cachyos) |

`distributing` означает, что опубликованная версия установилась через клиентский flake из публичного кэша на новом раннере. `building` и `error` описывают нового кандидата. Прошлая рабочая версия остаётся доступна. Время в бейджах указано в UTC.

## Установка

Добавьте input в свой `flake.nix`.

```nix
inputs.nix-repo.url = "github:Frysuni/nix-repo";
```

Serena можно подключить сразу через `packages`, `nixosModules.serena` или `homeModules.serena`. Flake скачивает её готовый архив по SHA-256.

Для остальных пакетов на NixOS сначала добавьте `inputs.nix-repo.nixosModules.cache` в список модулей и активируйте конфигурацию. Модуль включает `fetch-closure` и добавляет публичный ключ нашего кэша. При standalone Home Manager внесите эти параметры в конфигурацию Nix на хосте. Ключ лежит в [cache.pub](cache.pub).

```ini
extra-experimental-features = fetch-closure
extra-trusted-public-keys = <строка из cache.pub>
```

После этого выберите способ подключения. В примерах `inputs` доступен из `outputs` вашего flake. Для отдельных файлов модулей его можно передать через `specialArgs` в NixOS или `extraSpecialArgs` в Home Manager.

```nix
# NixOS
{ pkgs, ... }: {
  environment.systemPackages = [
    inputs.nix-repo.packages.${pkgs.stdenv.hostPlatform.system}.strata
  ];
}
```

```nix
# Home Manager
{ pkgs, ... }: {
  home.packages = [
    inputs.nix-repo.packages.${pkgs.stdenv.hostPlatform.system}.codex-switch
  ];
}
```

```nix
# NixOS. Добавляет GVfs для Strata и Proton в Steam.
{
  imports = [ inputs.nix-repo.nixosModules.default ];
  programs.nix-repo.strata.enable = true;
  programs.nix-repo.proton-cachyos.enable = true;
}
```

```nix
# Home Manager. Добавляет MCP-серверы в programs.mcp.servers.
{
  imports = [ inputs.nix-repo.homeModules.default ];
  programs.nix-repo.serena.enable = true;
  programs.nix-repo.codebase-memory-mcp.enable = true;
}
```

Доступны также отдельные модули `nixosModules.<пакет>` и `homeModules.<пакет>`. Пакет Proton можно напрямую передать в `programs.steam.extraCompatPackages`. Модуль Home Manager кладёт ссылку на выход `steamcompattool` в `$XDG_DATA_HOME/Steam/compatibilitytools.d`. Для обновления input выполните `nix flake update nix-repo`.

## Что скачивается

| Пакет | Источник и упаковка |
| --- | --- |
| Codex ChatGPT Web | Официальный Linux AppImage или AppImage из upstream-сборки HEAD. CI извлекает его, патчит интерпретатор Bun и пересчитывает манифест runtime. В пакет входят команда `codex-web-gpt`, desktop entry и иконка. |
| Strata | Официальный tarball с готовым ELF или сборка по upstream flake. Nix-обёртка подключает GTK и GStreamer. Системный модуль включает GVfs по умолчанию. |
| Serena | Готовый архив из нашего GitHub Release с Serena и зависимостями из upstream `uv.lock`. Python 3.14, PyGObject и GTK приходят из Nixpkgs. В Home Manager команда `serena start-mcp-server` регистрируется с контекстом Codex. |
| Codebase Memory MCP | Закреплённый HEAD, собранный через upstream `scripts/build.sh`, или официальный portable tarball при выборе релиза. Home Manager регистрирует MCP по stdio. Для Codex с Home Manager включите `programs.codex.enableMcpIntegration`. |
| Codex Switch | Официальный `cs-linux-amd64.tar.gz` или сборка Cargo по HEAD. В архиве пакета остаются executable и лицензии. Рецепт находится здесь, upstream для обновлений — `xjoker/codex-switch`. |
| OnlineFix Linux Launcher | Официальный `OFMELauncher.jar` и закреплённый Liberica Full JRE 8 с JavaFX из AUR-метаданных. Обёртка запускает Java через `steam-run`. Источник обновлений — релизы, поскольку upstream описывает ручную сборку в DevelNext. |
| FAF Client | Готовый `faf_unix_*.tar.gz`, wrapper из nix-gaming и OpenJDK. Для HEAD используется Gradle-рецепт nix-gaming. Пакет включает desktop entry и `faf-client-setup`. Пути к игре, Wine prefix и Proton задаются в настройках FAF. |
| Proton-CachyOS | Готовый x86_64 архив upstream для Steam Linux Runtime. Stable и nightly имеют свои атрибуты. Оба предоставляют `steamcompattool` без изменений в самом Proton. |

## Как работает публикация

Actions каждые 30 минут проверяет релизы и ветки через условные запросы GitHub API. При отставании релиза больше чем на пять коммитов пакеты с поддержкой сборки из HEAD переходят на этот путь. Статус обновляется отдельной веткой. Матрица собирает только новых кандидатов и продолжает работу при ошибке отдельного пакета.

Рецепты используют `cache.nixos.org` и, при наличии подходящих путей, `nix-gaming.cachix.org`. Actions проверяет CLI и MCP-ответы либо структуру выходов для графических приложений и Proton. Временные Actions-артефакты удаляются после успешной публикации. Готовые NAR с отсутствующими в официальном кэше путями публикуются в GitHub Releases. Индекс `.narinfo` в GitHub Pages подписан ключом репозитория или официальным ключом NixOS. Перед обновлением `published.json` отдельный раннер устанавливает пакет из публичного источника и запускает проверку. Предупреждение установки или запуска останавливает продвижение этого пакета.

Для Serena CI собирает переносимый архив и проверяет, что в нём нет путей из Nix store сборочной машины. Flake скачивает файл по `fetchurl` с SHA-256 и создаёт обёртки для Python из Nixpkgs. Раннер проверяет установку Serena, MCP `initialize` и обе команды справки без `fetch-closure` и отдельного ключа.

Для выпусков в формате NAR flake использует `fetchClosure` при вычислении, а локальная derivation связывает готовые выходы, включая отдельный выход Proton. Теги и ссылки на соответствующие исходники доступны в описаниях Releases.

Для добавления пакета внесите запись в `catalog.json` и положите flake в `packages/<имя>`. CI передаёт ему зафиксированный `source.json`. `ci/update.py --self-test` проверяет правило выбора источника. Запуск [Update packages](https://github.com/Frysuni/nix-repo/actions/workflows/update.yml) вручную принимает имя одного пакета и флаг повтора.
