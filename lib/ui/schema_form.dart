// A form built from a JSON Schema, as the agent declares its config sections and its actions' input: objects with
// their properties, strings (a choice for an enum, hidden for a secret, a text area where asked), numbers, switches,
// lists of strings one per line, maps of strings one "key: value" per line. Anything else is edited as JSON.
//
// The value is plain JSON. An emptied field is removed, so the agent's default applies; a secret reads "***" and stays
// so until something is typed in its place.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../brand/theme.dart';
import 'common.dart';

const secretMask = '***';

/// A change to a value: the new value from the current one. Changes travel up as functions, so two changes in one
/// frame both land on the latest value.
typedef ValueUpdate = Object? Function(Object? current);

class SchemaField extends StatelessWidget {
  const SchemaField({
    super.key,
    required this.schema,
    required this.value,
    required this.onChanged,
    this.name = '',
    this.required = false,
    this.depth = 0,
  });

  final Map<String, dynamic> schema;
  final Object? value;

  /// Called with each change; its result null removes the value.
  final ValueChanged<ValueUpdate> onChanged;

  void _set(Object? v) => onChanged((_) => v);

  /// The property's key; '' for a whole section.
  final String name;
  final bool required;
  final int depth;

  String get _type {
    final t = schema['type'];
    if (t is String) return t;
    if (t is List) return t.whereType<String>().firstWhere((x) => x != 'null', orElse: () => 'string');
    if (schema['properties'] is Map) return 'object';
    if (schema['enum'] is List) return 'string';
    return 'json';
  }

  String get _title => '${schema['title'] ?? name}';

  String? get _description => schema['description'] as String?;

  /// What the field shows when empty: the default, else an example.
  String? get _hint {
    final d = schema['default'];
    if (d != null && d is! Map && d is! List) return '$d';
    final e = schema['examples'];
    if (e is List && e.isNotEmpty) return '${e.first}';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final props = schema['properties'];
    switch (_type) {
      case 'object' when props is Map:
        return _object(context, Map<String, dynamic>.from(props));
      case 'object' when schema['additionalProperties'] is Map && (schema['additionalProperties'] as Map)['type'] == 'string':
        return _labelled(context, _MapField(fieldKey: '$key', value: value, onChanged: _set));
      case 'array' when schema['items'] is Map && (schema['items'] as Map)['type'] == 'string':
        return _labelled(context, _LinesField(fieldKey: '$key', value: value, onChanged: _set));
      case 'boolean':
        return _boolean(context);
      case 'string' when schema['enum'] is List:
        return _labelled(context, _choice(context));
      case 'string':
        return _labelled(
          context,
          _TextValue(
            key: ValueKey('$key/text'),
            value: value,
            hint: _hint,
            secret: schema['writeOnly'] == true,
            area: schema['x-widget'] == 'textarea',
            onChanged: (text) => _set(text == secretMask ? secretMask : (text.isEmpty && !required ? null : text)),
          ),
        );
      case 'integer' || 'number':
        return _labelled(
          context,
          _TextValue(
            key: ValueKey('$key/number'),
            value: value,
            hint: _hint,
            number: true,
            onChanged: (text) {
              if (text.trim().isEmpty) return _set(null);
              // Not a number: sent as typed, and the agent says what is wrong.
              _set(_type == 'integer' ? (int.tryParse(text.trim()) ?? text) : (num.tryParse(text.trim()) ?? text));
            },
          ),
        );
      default:
        return _labelled(context, _JsonField(fieldKey: '$key', value: value, onChanged: _set));
    }
  }

  Widget _object(BuildContext context, Map<String, dynamic> props) {
    final t = context.tokens;
    final current = value is Map ? Map<String, dynamic>.from(value as Map) : <String, dynamic>{};
    final needed = [...?(schema['required'] as List?)?.map((e) => '$e')];
    final fields = [
      for (final MapEntry(key: k, value: s) in props.entries)
        if (s is Map)
          SchemaField(
            key: ValueKey('$key/$k'),
            name: k,
            schema: Map<String, dynamic>.from(s),
            value: current[k],
            required: needed.contains(k),
            depth: depth + 1,
            onChanged: (update) => onChanged((latest) {
              final next = latest is Map ? Map<String, dynamic>.from(latest) : <String, dynamic>{};
              final v = update(next[k]);
              v == null ? next.remove(k) : next[k] = v;
              return next.isEmpty && !required && depth > 0 ? null : next;
            }),
          ),
    ];
    if (depth == 0) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: fields);
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_title, style: Theme.of(context).textTheme.titleSmall),
          if (_description != null) Text(_description!, style: Theme.of(context).textTheme.bodySmall),
          Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.only(left: 14),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: t.line, width: 2))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: fields),
          ),
        ],
      ),
    );
  }

  Widget _labelled(BuildContext context, Widget field) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (name.isNotEmpty)
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(child: Text(_title, style: Theme.of(context).textTheme.titleSmall)),
                const SizedBox(width: 8),
                Text(name, style: context.mono),
              ],
            ),
          if (_description != null)
            Padding(padding: const EdgeInsets.only(bottom: 2), child: Text(_description!, style: Theme.of(context).textTheme.bodySmall)),
          const SizedBox(height: 4),
          field,
        ],
      ),
    );
  }

  Widget _choice(BuildContext context) {
    final options = [for (final o in schema['enum'] as List) '$o'];
    final current = value == null ? null : '$value';
    return DropdownButtonFormField<String>(
      key: ValueKey('$key/choice'),
      initialValue: options.contains(current) ? current : null,
      isExpanded: true,
      style: Theme.of(context).textTheme.bodyMedium,
      hint: _hint == null ? null : Text(_hint!),
      items: [
        if (!required) DropdownMenuItem<String>(value: null, child: Text(_hint == null ? '—' : context.l.defaultValue(_hint!))),
        for (final o in options) DropdownMenuItem(value: o, child: Text(o)),
      ],
      onChanged: _set,
    );
  }

  Widget _boolean(BuildContext context) {
    final on = value is bool ? value as bool : schema['default'] == true;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_title, style: Theme.of(context).textTheme.titleSmall),
                if (_description != null) Text(_description!, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Switch(value: on, onChanged: _set),
        ],
      ),
    );
  }
}

/// A text field that keeps its own text while the value around it changes.
class _TextValue extends StatefulWidget {
  const _TextValue({super.key, required this.value, required this.onChanged, this.hint, this.secret = false, this.area = false, this.number = false});

  final Object? value;
  final ValueChanged<String> onChanged;
  final String? hint;
  final bool secret;
  final bool area;
  final bool number;

  @override
  State<_TextValue> createState() => _TextValueState();
}

class _TextValueState extends State<_TextValue> {
  /// A secret the agent has: emptied, the field gives the mask back, which keeps it.
  late final bool kept = widget.secret && widget.value == secretMask;

  late final TextEditingController text = TextEditingController(
    text: widget.value == null || (widget.secret && widget.value == secretMask) ? '' : '${widget.value}',
  );

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return TextField(
      controller: text,
      obscureText: widget.secret,
      minLines: widget.area ? 4 : 1,
      maxLines: widget.area ? 14 : 1,
      keyboardType: widget.number ? TextInputType.number : (widget.area ? TextInputType.multiline : TextInputType.text),
      decoration: InputDecoration(hintText: kept ? l.secretKept : (widget.hint == null ? null : l.defaultValue(widget.hint!))),
      onChanged: (v) => widget.onChanged(kept && v.isEmpty ? secretMask : v),
    );
  }
}

/// A list of strings, one per line.
class _LinesField extends StatefulWidget {
  const _LinesField({required this.fieldKey, required this.value, required this.onChanged});

  final String fieldKey;
  final Object? value;
  final ValueChanged<Object?> onChanged;

  @override
  State<_LinesField> createState() => _LinesFieldState();
}

class _LinesFieldState extends State<_LinesField> {
  late final TextEditingController text =
      TextEditingController(text: widget.value is List ? (widget.value as List).map((e) => '$e').join('\n') : '');

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: text,
      minLines: 2,
      maxLines: 10,
      keyboardType: TextInputType.multiline,
      decoration: InputDecoration(hintText: context.l.onePerLine),
      onChanged: (v) {
        final lines = [for (final line in v.split('\n')) if (line.trim().isNotEmpty) line.trim()];
        widget.onChanged(lines.isEmpty ? null : lines);
      },
    );
  }
}

/// A map of strings, one "key: value" per line.
class _MapField extends StatefulWidget {
  const _MapField({required this.fieldKey, required this.value, required this.onChanged});

  final String fieldKey;
  final Object? value;
  final ValueChanged<Object?> onChanged;

  @override
  State<_MapField> createState() => _MapFieldState();
}

class _MapFieldState extends State<_MapField> {
  late final TextEditingController text = TextEditingController(
    text: widget.value is Map ? [for (final e in (widget.value as Map).entries) '${e.key}: ${e.value}'].join('\n') : '',
  );

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: text,
      minLines: 2,
      maxLines: 10,
      keyboardType: TextInputType.multiline,
      decoration: InputDecoration(hintText: context.l.keyValuePerLine),
      onChanged: (v) {
        final map = <String, String>{};
        for (final line in v.split('\n')) {
          final cut = line.indexOf(':');
          if (cut <= 0) continue;
          map[line.substring(0, cut).trim()] = line.substring(cut + 1).trim();
        }
        widget.onChanged(map.isEmpty ? null : map);
      },
    );
  }
}

/// Anything the form does not draw: JSON, sent when it parses.
class _JsonField extends StatefulWidget {
  const _JsonField({required this.fieldKey, required this.value, required this.onChanged});

  final String fieldKey;
  final Object? value;
  final ValueChanged<Object?> onChanged;

  @override
  State<_JsonField> createState() => _JsonFieldState();
}

class _JsonFieldState extends State<_JsonField> {
  late final TextEditingController text =
      TextEditingController(text: widget.value == null ? '' : const JsonEncoder.withIndent('  ').convert(widget.value));
  bool bad = false;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: text,
      minLines: 2,
      maxLines: 12,
      style: context.mono.copyWith(fontSize: 13, color: context.tokens.text),
      decoration: InputDecoration(errorText: bad ? context.l.notJson : null),
      onChanged: (v) {
        if (v.trim().isEmpty) {
          setState(() => bad = false);
          return widget.onChanged(null);
        }
        try {
          final parsed = jsonDecode(v);
          setState(() => bad = false);
          widget.onChanged(parsed);
        } catch (_) {
          setState(() => bad = true);
        }
      },
    );
  }
}
