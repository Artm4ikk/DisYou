import 'package:flutter_test/flutter_test.dart';
import 'package:discyou/main.dart';

void main() {
  test('presence is online only while heartbeat is newer than two minutes', () {
    final now = DateTime.utc(2026, 12, 17, 12);

    expect(isDiscYouUserOnline(null, now: now), isFalse);
    expect(
      isDiscYouUserOnline(now.subtract(const Duration(seconds: 119)), now: now),
      isTrue,
    );
    expect(
      isDiscYouUserOnline(now.subtract(const Duration(minutes: 2)), now: now),
      isFalse,
    );
    expect(
      isDiscYouUserOnline(now.subtract(const Duration(minutes: 5)), now: now),
      isFalse,
    );
  });

  test('email validation accepts a basic email address', () {
    expect(isValidDiscYouEmail('user@example.com'), isTrue);
    expect(isValidDiscYouEmail(' first.last+tag@example.co.uk '), isTrue);
    expect(isValidDiscYouEmail(''), isFalse);
    expect(isValidDiscYouEmail('missing-at.example.com'), isFalse);
    expect(isValidDiscYouEmail('user@localhost'), isFalse);
    expect(isValidDiscYouEmail('user@@example.com'), isFalse);
    expect(isValidDiscYouEmail('user@.example.com'), isFalse);
    expect(isValidDiscYouEmail('user@example.com.'), isFalse);
    expect(isValidDiscYouEmail('first..last@example.com'), isFalse);
    expect(isValidDiscYouEmail('.first@example.com'), isFalse);
    expect(isValidDiscYouEmail('first.@example.com'), isFalse);
    expect(isValidDiscYouEmail('user@-example.com'), isFalse);
    expect(isValidDiscYouEmail('user@example-.com'), isFalse);
    expect(isValidDiscYouEmail('user@example..com'), isFalse);
    expect(isValidDiscYouEmail('user@example.c'), isFalse);
    expect(isValidDiscYouEmail('user@exa mple.com'), isFalse);
    expect(isValidDiscYouEmail('user name@example.com'), isFalse);
  });

  test('phone validation accepts international E.164 numbers', () {
    expect(isValidDiscYouPhone('+4915112345678'), isTrue);
    expect(isValidDiscYouPhone('+79991234567'), isTrue);
    expect(isValidDiscYouPhone('+12345678'), isTrue);
    expect(isValidDiscYouPhone('4915112345678'), isFalse);
    expect(isValidDiscYouPhone('+0123456789'), isFalse);
    expect(isValidDiscYouPhone('+1234567'), isFalse);
    expect(isValidDiscYouPhone('+1234567890123456'), isFalse);
    expect(isValidDiscYouPhone('+49 151 12345678'), isFalse);
  });

  test('phone validation accepts international E.164 numbers', () {
    expect(isValidDiscYouPhone('+4915112345678'), isTrue);
    expect(isValidDiscYouPhone('+79991234567'), isTrue);
    expect(isValidDiscYouPhone('+12345678'), isTrue);
    expect(isValidDiscYouPhone('4915112345678'), isFalse);
    expect(isValidDiscYouPhone('+0123456789'), isFalse);
    expect(isValidDiscYouPhone('+1234567'), isFalse);
    expect(isValidDiscYouPhone('+1234567890123456'), isFalse);
    expect(isValidDiscYouPhone('+49 151 12345678'), isFalse);
  });

  test('username validation accepts only 3-24 lowercase letters, digits and underscores', () {
    expect(isValidDiscYouUsername('disc_you_24'), isTrue);
    expect(isValidDiscYouUsername('abc'), isTrue);
    expect(isValidDiscYouUsername('ab'), isFalse);
    expect(isValidDiscYouUsername('UPPER'), isFalse);
    expect(isValidDiscYouUsername('bad-name'), isFalse);
    expect(isValidDiscYouUsername('name with spaces'), isFalse);
    expect(isValidDiscYouUsername('a' * 24), isTrue);
    expect(isValidDiscYouUsername('a' * 25), isFalse);
  });

  test('message validation rejects blank and over-limit content', () {
    expect(isValidDiscYouMessage('hello'), isTrue);
    expect(isValidDiscYouMessage('  hello  '), isTrue);
    expect(isValidDiscYouMessage('   '), isFalse);
    expect(isValidDiscYouMessage('a' * 4000), isTrue);
    expect(isValidDiscYouMessage('a' * 4001), isFalse);
    expect(isValidDiscYouMessage('  ' + 'a' * 4000 + '  '), isTrue);
  });


  testWidgets('shows setup instructions when Supabase is not configured',
      (tester) async {
    await tester.pumpWidget(const DiscYouApp(configured: false));

    expect(find.text('DiscYou почти готов'), findsOneWidget);
    expect(find.text('Что потребуется'), findsOneWidget);
    expect(find.textContaining('SUPABASE_URL'), findsOneWidget);
  });
}
