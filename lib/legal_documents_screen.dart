import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const Color discYouBackground = Color(0xFF0B0814);
const Color discYouSurface = Color(0xFF171126);
const Color discYouPurple = Color(0xFF9B5CFF);

const _legalDocuments = <_LegalDocument>[
  _LegalDocument('Пользовательское соглашение', 'legal/01-user-agreement.md', Icons.gavel_rounded),
  _LegalDocument('Политика конфиденциальности', 'legal/02-privacy-policy.md', Icons.privacy_tip_outlined),
  _LegalDocument('Согласие на обработку данных', 'legal/03-personal-data-consent.md', Icons.fact_check_outlined),
  _LegalDocument('Правила сообществ', 'legal/04-community-rules.md', Icons.groups_outlined),
  _LegalDocument('Удаление аккаунта', 'legal/05-account-deletion.md', Icons.person_remove_outlined),
];

class _LegalDocument {
  const _LegalDocument(this.title, this.asset, this.icon);
  final String title;
  final String asset;
  final IconData icon;
}

class LegalDocumentsScreen extends StatelessWidget {
  const LegalDocumentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Документы DiscYou')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: discYouPurple.withOpacity(0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: discYouPurple.withOpacity(0.35)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, color: Color(0xFFD8BFFF)),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Документы DiscYou. Редакция от 17 декабря 2026 года. '
                    'Тексты являются текущей проектной редакцией и могут обновляться.',
                    style: TextStyle(color: Colors.white70, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          ..._legalDocuments.map((document) => Card(
            color: discYouSurface,
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ListTile(
              leading: Icon(document.icon, color: discYouPurple),
              title: Text(document.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Редакция от 17.12.2026', style: TextStyle(color: Colors.white54)),
              trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white54),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => _LegalDocumentView(document: document)),
              ),
            ),
          )),
          const SizedBox(height: 8),
          const Text(
            'Вопросы по документам: a60986494@gmail.com',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _LegalDocumentView extends StatelessWidget {
  const _LegalDocumentView({required this.document});
  final _LegalDocument document;

  List<Widget> _formatDocument(String source) {
    final widgets = <Widget>[];
    for (final rawLine in source.split('\n')) {
      final line = rawLine.trimRight();
      if (line.trim().isEmpty) {
        widgets.add(const SizedBox(height: 8));
      } else if (line.startsWith('# ')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Text(line.substring(2), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        ));
      } else if (line.startsWith('## ')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(line.substring(3), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFFD8BFFF))),
        ));
      } else if (line.startsWith('> ')) {
        widgets.add(Container(
          width: double.infinity,
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: Colors.amber.withOpacity(0.08),
            border: Border.all(color: Colors.amber.withOpacity(0.28)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(line.substring(2).replaceAll('**', ''), style: const TextStyle(color: Colors.white70, height: 1.45)),
        ));
      } else if (line.startsWith('- ')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('•  ', style: TextStyle(color: Color(0xFFC7A6FF), fontSize: 16)),
            Expanded(child: Text(line.substring(2).replaceAll('**', ''), style: const TextStyle(color: Colors.white70, height: 1.45))),
          ]),
        ));
      } else if (line.startsWith('---')) {
        widgets.add(const Divider(color: Colors.white24, height: 22));
      } else {
        widgets.add(Text(
          line.replaceAll('**', ''),
          style: const TextStyle(color: Colors.white70, height: 1.5, fontSize: 14),
        ));
      }
    }
    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(document.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: FutureBuilder<String>(
        future: rootBundle.loadString(document.asset),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return const Center(child: Text('Не удалось открыть документ.'));
          }
          return SelectionArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: _formatDocument(snapshot.data!),
            ),
          );
        },
      ),
    );
  }
}
