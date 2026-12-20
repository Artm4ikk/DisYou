# DiscYou

**Your community. Your vibe.**

DiscYou — приложение для общения, сообществ и личных сообщений на Flutter и Supabase.

## Документация

- [Описание проекта, функции и тестирование](docs/PROJECT.md)
- [Пользовательское соглашение](legal/01-user-agreement.md)
- [Политика обработки персональных данных](legal/02-privacy-policy.md)
- [Форма согласия](legal/03-personal-data-consent.md)
- [Правила сообществ](legal/04-community-rules.md)
- [Порядок удаления аккаунта](legal/05-account-deletion.md)

Юридические документы пока являются проектами и требуют проверки перед публичным запуском.

## Технологии
Flutter / Dart, Supabase Auth, Postgres и Realtime.

## Локальный запуск
```bash
flutter pub get
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_PUBLISHABLE_KEY
```

Используйте только публичный ключ клиента. Не добавляйте серверные секреты в приложение.

## Проверка
```bash
flutter analyze
flutter test
```

Текущие функции и ограничения описаны в документации проекта. Сборка APK и проверка на устройствах выполняются отдельно.
