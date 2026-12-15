import 'package:flutter_test/flutter_test.dart';
import 'package:discyou/main.dart';

void main() {
  testWidgets('shows setup instructions when Supabase is not configured',
      (tester) async {
    await tester.pumpWidget(const DiscYouApp(configured: false));

    expect(find.text('DiscYou почти готов'), findsOneWidget);
    expect(find.text('Что потребуется'), findsOneWidget);
    expect(find.textContaining('SUPABASE_URL'), findsOneWidget);
  });
}
