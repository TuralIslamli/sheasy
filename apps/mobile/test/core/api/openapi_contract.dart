import 'dart:io';

import 'package:dio/dio.dart';
import 'package:yaml/yaml.dart';

/// `flutter test` runs in `apps/mobile`.
final _spec = loadYaml(File('../../specs/api.openapi.yaml').readAsStringSync()) as YamlMap;

/// What in [o] differs from `specs/api.openapi.yaml`: path and method, names of
/// the query parameters and of the top-level body fields, required ones.
/// shortcut: names only; types, formats and nested fields are not compared.
List<String> contractProblems(RequestOptions o) {
  final path = o.uri.path;
  final found = _operation(o.method.toLowerCase(), path);
  if (found == null) return ['${o.method} $path is not in the spec'];
  final (item, op) = found;

  final params = [
    for (final p in [...?item['parameters'] as List?, ...?op['parameters'] as List?])
      if (_resolve(p as Map)['in'] == 'query') _resolve(p),
  ];
  final sent = o.uri.queryParametersAll.keys.toSet();
  final problems = _names(
    'query parameter',
    sent,
    known: {for (final p in params) p['name'] as String},
    required: {for (final p in params) if (p['required'] == true) p['name'] as String},
  );

  final data = o.data;
  final fields = data is Map ? data.keys.cast<String>().toSet() : <String>{};
  final request = op['requestBody'] as Map?;
  if (request == null) {
    if (data != null) problems.add('a body is sent, the spec has none');
  } else if (data == null) {
    // Not left to the required fields: a PATCH has none.
    if (_resolve(request)['required'] == true) problems.add('the body is missing');
  } else if (data is! Map) {
    problems.add('the body is not a JSON object');
  } else {
    final content = _resolve(request)['content'] as Map;
    final variants = [
      for (final (known, required) in _shapes(content.values.first['schema'] as Map))
        _names('body field', fields, known: known, required: required)
    ]..sort((a, b) => a.length.compareTo(b.length));
    problems.addAll(variants.first); // `oneOf`: the closest variant
  }
  return [for (final p in problems) '${o.method} $path: $p'];
}

List<String> _names(String what, Set<String> sent,
        {required Set<String> known, required Set<String> required}) =>
    [
      for (final n in sent.difference(known)) '$what «$n» is not in the spec',
      for (final n in required.difference(sent)) 'required $what «$n» is missing',
    ];

/// The path item and the operation; a literal path wins over a template.
(Map, Map)? _operation(String method, String path) {
  final paths = _spec['paths'] as Map;
  final templates = paths.keys.cast<String>().where((t) => RegExp(
          '^${t.split(RegExp(r'\{[^}]+\}')).map(RegExp.escape).join('[^/]+')}\$')
      .hasMatch(path));
  for (final t in [if (paths.containsKey(path)) path, ...templates]) {
    final item = paths[t] as Map;
    if (item[method] is Map) return (item, item[method] as Map);
  }
  return null;
}

Map _resolve(Map node) {
  final ref = node[r'$ref'] as String?;
  if (ref == null) return node;
  Object? target = _spec;
  for (final key in ref.substring(2).split('/')) {
    target = (target as Map)[key];
  }
  return _resolve(target as Map);
}

/// (known, required) field names of a body schema, one entry per `oneOf` variant.
List<(Set<String>, Set<String>)> _shapes(Map node) {
  final s = _resolve(node);
  var shapes = [
    (
      {...?(s['properties'] as Map?)?.keys.cast<String>()},
      {...?(s['required'] as List?)?.cast<String>()},
    )
  ];
  List<(Set<String>, Set<String>)> merge(Iterable<(Set<String>, Set<String>)> other) => [
        for (final a in shapes)
          for (final b in other) ({...a.$1, ...b.$1}, {...a.$2, ...b.$2})
      ];
  for (final part in [...?s['allOf'] as List?]) {
    shapes = merge(_shapes(part as Map));
  }
  final variants = [...?(s['oneOf'] ?? s['anyOf']) as List?];
  return variants.isEmpty
      ? shapes
      : merge([for (final v in variants) ..._shapes(v as Map)]);
}
