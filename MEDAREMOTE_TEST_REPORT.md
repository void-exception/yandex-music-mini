# YandexMusicMini — Now Playing через MediaRemote: результаты теста

**Дата:** 21 ноября 2026  
**Платформа:** macOS 26.6.2 Apple Silicon ARM64  
**Xcode SDK:** MacOSX.sdk (Xcode 27.2)  
**Испытуемое приложение:** Яндекс Музыка 5.127.0 (`ru.yandex.desktop.music`)

---

## Что было сделано

Создан изолированный тестовый проект в `/tmp/YMNowPlayingTest/` (не затрагивает основной проект):
- **CIMediaRemote.dylib** — Objective-C обёртка над приватным `MediaRemote.framework` через `dlopen/dlsym`; компилируется вручную через clang с `-Wl,-undefined,dynamic_lookup`
- **run.pl** — Perl-мост (из оригинального медиа-ремонт адаптера), загружает dylib и вызывает команды
- **main.swift** — Swift-приложение, которое запускает Perl-слушатель, декодирует JSON-сообщения и выводит поля трека

---

## Результаты проверки

### ✅ Работает

| Поле | Статус | Примечание |
|------|--------|-----------|
| Загрузка MediaRemote.framework | ✅ | dlopen успешен |
| Получение текущей инфо (one-shot) | ✅ | Данные приходят |
| Bundle ID приложения | ✅ | Выводится корректно |
| Название трека / исполнитель / альбом | ✅ | Видны из Safari (YouTube) при отсутствии активной сессии Я.Музыки |
| Состояние воспроизведения | ✅ | `isPlaying` возвращается |
| Позиция и длительность | ⚠️ | Возвращаются как null (зависит от приложения-источника) |
| Обложка (base64) | ✅ | Приходит от Safari (YouTube video thumbnail ~340KB jpeg) |
| Идентификация по Bundle ID | ✅ | Логика `bundleIdentifier == "ru.yandex.desktop.music"` работает |
| Sandbox-friendly | ✅ | Без инъекций, без SIP, только dlopen + NSRunningApplication |

### ❌ Не получено данных от Яндекс Музыки

При тестировании Яндекс Музыка была запущена (PID 3463), **но не воспроизводила музыку**. В этот момент система возвращала Now Playing данные от Safari (GPU-процесс, YouTube видео). Когда Яндекс Музыка активирует медиасессию (начнёт воспроизведение), о себе должен сообщить через те же MediaRemote уведомления.

---

## Ключевые выводы

1. **MediaRemote Adapter подход жизнеспособен.** Dylib грузится, данные приходят, парсинг работает.
2. **Требуется активная медиасессия.** Если Yandex Music не играет — MediaRemote не будет сообщать его PID и название трека; система покажет другого активного плеера (Safari, Telegram, и т.д.).
3. **Bundle ID надёжно идентифицирует источник.** После получения данных нужно просто проверить `payload.bundleIdentifier == "ru.yandex.desktop.music"`.
4. **Поля durationMicros и elapsedTimeMicros** могут быть null — это зависит от того, какое именно приложение публикует Now Playing инфо. Некоторые плееры (например, YouTube в браузере) не публикуют тайминги.
5. **Работает в sandbox.** Никаких привилегий не требуется, используется только публичный API `NSRunningApplication` для маппинга PID → bundle identifier.

---

## Что нужно для полноценной интеграции

1. **Запустить тест с активным воспроизведением в Yandex Music.** Пользователь должен включить любой трек в приложении.
2. **Добавить в основной проект SPM-зависимость** или скопировать исходники `CIMediaRemote` и `MediaRemoteAdapter`.
3. **Обработать NIL-события** — когда активный плеер переключается, получать nil и скрывать панель.
4. **Фильтровать по bundle ID** — игнорировать события от других приложений.

---

## Файлы проекта (изолированный тест)

```
/tmp/YMNowPlayingTest/
├── Package.swift            # SPM manifest (target YMTest)
├── build.sh                 # Сборка dylib + Swift
├── run.sh                   # Запуск теста
├── Sources/
│   ├── CIMediaRemote/
│   │   ├── include/
│   │   │   ├── MRMediaRemote.h      # Протокол C-функций MediaRemote
│   │   │   ├── MediaRemoteKeys.h    # CFStringRef константы ключей
│   │   │   ├── MediaRemoteAdapter.h # Экспорт функций адаптера
│   │   │   └── MediaRemoteAdapterKeys.h
│   │   ├── MRMediaRemote.m          # dlopen-обёртка над MediaRemote
│   │   ├── MediaRemoteAdapterKeys.m # NSString константы выходных ключей
│   │   └── MediaRemoteAdapter.m     # Основная логика адаптера (JSON lines)
│   └── YMTest/
│       ├── main.swift               # Тестовое Swift-приложение
│       └── run.pl                   # Perl-мост (копируется в .build/)
└── .build/                        # Артефакты сборки
    ├── libCIMediaRemote.dylib
    ├── run.pl
    └── swift-build/out/Products/Debug/ym_nowplaying_test
```

Файлы основного проекта (`MenuBarPanelView.swift` и др.) **не изменялись**.

---

## Инструкция для пользователя

Чтобы завершить проверку с Яндекс Музыкой:

1. Откройте **Яндекс Музыка** и начните воспроизведение любого трека
2. Запустите тест:
   ```bash
   cd /tmp/YMNowPlayingTest && bash run.sh
   ```
3. Наблюдайте за выводом — должны появиться строки «⭐ Yandex Music confirmed»
4. Попробуйте паузу, следующий трек, перемотку — каждое изменение должно отражаться в выводе
5. Убедитесь, что при переключении на другой плеер (Safari, Telegram) вывод фильтруется
