// Small pieces the pages share: section headings, status words, run rows, times.
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../brand/theme.dart';
import '../l10n/app_localizations.dart';

extension L10n on BuildContext {
  AppLocalizations get l => AppLocalizations.of(this);
}

/// A run's status as a word: the brand never shows it as a colour.
String statusWord(AppLocalizations l, RunStatus s) => switch (s) {
      RunStatus.queued => l.statusQueued,
      RunStatus.running => l.statusRunning,
      RunStatus.waitingOwner => l.statusWaiting,
      RunStatus.done => l.statusDone,
      RunStatus.error => l.statusError,
      RunStatus.interrupted => l.statusInterrupted,
    };

/// The time for today, the day and time otherwise.
String timeLabel(BuildContext context, DateTime at) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  final now = DateTime.now();
  final today = at.year == now.year && at.month == now.month && at.day == now.day;
  return (today ? DateFormat.Hm(locale) : DateFormat('d MMM HH:mm', locale)).format(at);
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(text.toUpperCase(), style: context.label),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

class LinkButton extends StatelessWidget {
  const LinkButton(this.text, {super.key, required this.onPressed});

  final String text;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: Text(text, style: TextStyle(fontSize: 12, color: context.tokens.muted, decoration: TextDecoration.underline)),
      ),
    );
  }
}

class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key, this.lede});

  final String text;
  final String? lede;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text, style: Theme.of(context).textTheme.headlineSmall),
        if (lede != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(lede!, style: TextStyle(color: context.tokens.muted))),
      ],
    );
  }
}

/// One run on a line: time, origin, title (and outcome), status word.
class RunRow extends StatelessWidget {
  const RunRow({super.key, required this.run, required this.onTap, this.boxed = false, this.showId = false});

  final Run run;
  final VoidCallback onTap;
  final bool boxed;
  final bool showId;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final outcome = run.status == RunStatus.error ? (run.error ?? '') : opening(run.answer, 140);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(boxed ? 10 : 0),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: boxed
              ? BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(10))
              : BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showId) SizedBox(width: 44, child: Text('#${run.id}', style: context.mono)),
              SizedBox(width: 82, child: Text(timeLabel(context, run.createdAt), style: context.mono)),
              SizedBox(width: 60, child: Text(run.originName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.mono)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(run.headline, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500)),
                    if (outcome.isNotEmpty && !boxed)
                      Text(outcome, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: t.muted)),
                  ],
                ),
              ),
              if (run.writtenCount > 0) ...[
                const SizedBox(width: 12),
                Text(context.l.filesCount(run.writtenCount), style: context.mono),
              ],
              const SizedBox(width: 12),
              Text(statusWord(context.l, run.status), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A list that shows a word when it is empty.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(text, style: TextStyle(color: context.tokens.muted)));
}

/// What a list shows while it loads: a small ring and a word, in the place the list will take.
class LoadingNote extends StatelessWidget {
  const LoadingNote({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: t.muted)),
          const SizedBox(width: 10),
          Text(context.l.loading, style: TextStyle(color: t.muted)),
        ],
      ),
    );
  }
}

/// A problem in place of a list or a page: the message in bold (never a colour) and a way to try again.
class ErrorNote extends StatelessWidget {
  const ErrorNote(this.message, {super.key, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Flexible(child: Text(message, style: const TextStyle(fontWeight: FontWeight.w600))),
          if (onRetry != null) ...[const SizedBox(width: 12), LinkButton(context.l.retry, onPressed: onRetry!)],
        ],
      ),
    );
  }
}

/// One item of a list on a line: a name in mono, what it is, and something at the end. The rows of every list page.
class ItemRow extends StatelessWidget {
  const ItemRow({super.key, required this.name, this.description = '', this.trailing, this.leading, this.onTap, this.nameWidth = 260});

  final String name;
  final String description;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final double nameWidth;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 10)],
              SizedBox(
                width: nameWidth,
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.mono.copyWith(fontSize: 13, color: t.text)),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(description, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: t.muted))),
              if (trailing != null) ...[const SizedBox(width: 12), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}
