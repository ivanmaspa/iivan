# ИИван (Beta) — Быстрый офлайн AI-ассистент без цензуры

Полностью локальное Flutter-приложение на базе **llama.cpp** (`GGUF` + `mmproj`) для Android и iOS. Работает без облака, без подписок и без программной цензуры.

## Основные возможности (Beta)
- **Максимальная скорость:** `use_mmap`, GPU-ускорение (`Metal` на iOS / `Vulkan` на Android, `n_gpu_layers = -1`), `Flash Attention`, фоновый `Isolate` и режим мгновенного ответа для `DeepSeek-R1` без лишних рассуждений `<think>`.
- **Модели без цензуры и Hugging Face:** встроенная вкладка быстрых `abliterated` / `uncensored` моделей (`Qwen 2.5`, `Llama 3.2`, `Dolphin 3.0`), поиск по всему Hugging Face Hub, импорт локальных `.gguf` и менеджер загрузок с **докачкой (`HTTP Range`)**.
- **Офлайн-RAG по документам:** локальное извлечение текста из `.pdf` (`syncfusion_flutter_pdf`), `.docx` (`archive` + `xml`), `.txt` и кода + чанкинг с перекрытием + локальный **BM25-поиск** под вопрос пользователя.
- **Зрение (`mmproj`):** отправка фото с камеры или галереи в мультимодальные модели прямо на телефоне.
- **Защита от OOM / Jetsam:** проверка реальной свободной RAM перед загрузкой модели (порог 55% на iOS и 65% на Android).
- **Гибкие настройки и история в SQLite:** редактируемый System Prompt с пресетами, `Temperature`, `Top-P`, `Top-K`, `Repeat Penalty`, `n_ctx` (1024–8192), `n_threads`, `n_gpu_layers`, автоопределение Chat Template, счётчик `токен/сек` и перегенерация ответа.

---

## Скачать готовые файлы (Releases)
Готовые файлы **`app-release.apk`** и **`IIvan-unsigned.ipa`** автоматически публикуются в разделе **[Releases](https://github.com/ivanmaspa/iivan/releases)** после завершения сборки в **[Actions](https://github.com/ivanmaspa/iivan/actions)**.

---

### Установка на iPhone без ПК (за 3 минуты)
1. Перейдите в раздел **[Releases](https://github.com/ivanmaspa/iivan/releases)** этого репозитория и скачайте файл **`IIvan-unsigned.ipa`** через браузер Safari (нажмите «Загрузить», файл сохранится в приложение «Файлы» → «Загрузки»).
2. Откройте в Safari онлайн-подписчик **[sign.ipasign.online](https://sign.ipasign.online)** (или **[usescarlet.com](https://usescarlet.com)** → *Install* → *Direct Install*).
3. Выберите скачанный файл `IIvan-unsigned.ipa` из папки «Загрузки», нажмите **Sign** и подтвердите установку (**Установить**) во всплывающем окне iOS.
4. После загрузки иконки на рабочий стол перейдите в **Настройки → Основные → VPN и управление устройством**, нажмите на профиль корпоративного разработчика и выберите **Доверять**.

---

### Альтернатива для iPhone: SideStore / AltStore (через личный Apple ID)
1. Скачайте **`IIvan-unsigned.ipa`** из раздела **[Releases](https://github.com/ivanmaspa/iivan/releases)** (или из **Actions → Artifacts**).
2. Откройте **SideStore** (или **AltStore**) на iPhone, перейдите на вкладку **My Apps**, нажмите **`+`** и выберите **`IIvan-unsigned.ipa`**.
3. Бесплатная подпись действует 7 дней и обновляется в один тап внутри SideStore.

---

### Установка на Android
1. Перейдите в раздел **[Releases](https://github.com/ivanmaspa/iivan/releases)** и скачайте **`app-release.apk`**.
2. Откройте файл на смартфоне и подтвердите установку (разрешив установку из неизвестных источников).
