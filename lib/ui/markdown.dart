// The agent answers in Markdown: render it with the app's reading scale and colours, still selectable.
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../brand/theme.dart';

class FamulusMarkdown extends StatelessWidget {
  const FamulusMarkdown(this.data, {super.key});

  final String data;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final code = TextStyle(
      fontFamily: monoFamilies.first,
      fontFamilyFallback: monoFamilies.sublist(1),
      fontSize: 13,
      height: 1.45,
      color: t.text,
    );
    return MarkdownBody(
      data: data,
      selectable: true,
      styleSheet: MarkdownStyleSheet(
        p: text.bodyMedium,
        a: text.bodyMedium?.copyWith(color: t.leaf, decoration: TextDecoration.underline),
        em: const TextStyle(fontStyle: FontStyle.italic),
        strong: const TextStyle(fontWeight: FontWeight.w700),
        code: code.copyWith(backgroundColor: t.panel2),
        h1: text.headlineSmall,
        h2: text.titleLarge,
        h3: text.titleMedium,
        h4: text.titleSmall,
        h5: text.titleSmall,
        h6: text.titleSmall,
        blockquote: text.bodyMedium?.copyWith(color: t.muted),
        blockquoteDecoration: BoxDecoration(
          color: t.panel2,
          border: Border(left: BorderSide(color: t.line, width: 3)),
        ),
        blockquotePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        codeblockPadding: const EdgeInsets.all(12),
        codeblockDecoration: BoxDecoration(
          color: t.panel2,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: t.line),
        ),
        blockSpacing: 10,
        listIndent: 22,
        listBullet: text.bodyMedium,
        tableHead: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
        tableBody: text.bodyMedium,
        tableBorder: TableBorder.all(color: t.line),
        tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        horizontalRuleDecoration: BoxDecoration(border: Border(top: BorderSide(color: t.line))),
      ),
    );
  }
}
