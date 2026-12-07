# Состояние проекта

Реализован нативный проект `EGE.xcodeproj` для iOS 17+. Схема EGE открывает приложение и набор XCTest. В проект включены авторский банк из 188 заданий, четыре авторских варианта с 19/27/27/27 заданиями, генератор с 11 шаблонами и справочник по трём предметам.

| Область | Файлы |
| --- | --- |
| Приложение, темы и навигация | `App/EGEApp.swift`, `Core/Theme.swift`, `Features/Home.swift` |
| Банк и варианты ЕГЭ‑2027 | `Domain/Seed.swift`, `Domain/Specifications.swift`, `Domain/*Variant.swift`, `Features/Exam.swift` |
| Проверка и сохранение | `Domain/Bank.swift`, `Domain/Session.swift`, `Core/Persistence.swift`, `Features/SessionScreen.swift` |
| Импорт, OCR и вложения | `Domain/ImportService.swift`, `Domain/ImportParser.swift`, `Features/ImportScreen.swift`, `Core/RichText.swift` |
| Тренировки, статистика, теория и настройки | `Features/Training.swift`, `Features/Statistics.swift`, `Features/Theory.swift`, `Features/Settings.swift` |
| Автоматические проверки | `Tests/EGETests.swift`, `Package.swift` |

Официальные спецификации 2027 проверены по опубликованным архивам ФИПИ. Открытый интерфейс банка вернул HTTP 503. Материалы ФИПИ не включены в поставку. Подробности и ссылки приведены в README.

В Linux прошли 11 тестов доменной логики с компилятором Swift 6.2.3, синтаксическая проверка всех Swift-файлов и разбор Xcode-проекта как OpenStep plist. Сборка iOS и проверка платформенного интеграционного теста требуют Xcode. Ограничения импорта, визуализации и покрытия банка описаны в README и TODO.

Добавлен GitHub Actions workflow для сборки IPA на macOS. Сборка зависит от запуска в репозитории проекта. Режимы подписи и имена секретов описаны в README.

В 1.0.1 добавлены анимации нажатий и проверки ответа, раскрытие решения, плавные обновления прогресса и смена акцента. Пользовательская настройка анимаций и Reduce Motion управляют эффектами интерфейса.
