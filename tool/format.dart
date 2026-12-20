import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

const roots = ['lib', 'test', 'tool'];

/// The SDK formats expressions but intentionally preserves paragraph breaks.
/// Insert breaks at statement boundaries only, never inside strings or comments.
class _Spacing extends RecursiveAstVisitor<void> {
  _Spacing(this.source);

  final String source;
  final offsets = <int>{};

  void separate(AstNode before, AstNode after) {
    final gap = source.substring(before.end, after.offset);

    if (gap.trim().isEmpty && gap.split('\n').length == 2) {
      offsets.add(before.end);
    }
  }

  void members(ClassBody body) {
    final items = body.members;

    for (var i = 1; i < items.length; i++) {
      final left = items[i - 1];
      final right = items[i];

      if (left is FieldDeclaration && right is FieldDeclaration) {
        continue;
      }

      separate(left, right);
    }
  }

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    members(node.body);
    super.visitClassDeclaration(node);
  }

  @override
  void visitExtensionDeclaration(ExtensionDeclaration node) {
    members(node.body);
    super.visitExtensionDeclaration(node);
  }

  bool boundary(Statement statement) => switch (statement) {
    IfStatement() ||
    ForStatement() ||
    WhileStatement() ||
    TryStatement() ||
    SwitchStatement() ||
    FunctionDeclarationStatement() => true,
    _ => false,
  };

  @override
  void visitBlock(Block node) {
    final items = node.statements;

    for (var i = 1; i < items.length; i++) {
      final left = items[i - 1];
      final right = items[i];

      if (boundary(left) || boundary(right) || right is ReturnStatement) {
        separate(left, right);
      }
    }

    super.visitBlock(node);
  }
}

String addSpacing(String source) {
  final tree = parseString(content: source).unit;
  final spacing = _Spacing(source);

  tree.accept(spacing);

  if (spacing.offsets.isEmpty) {
    return source;
  }

  final result = StringBuffer();
  var start = 0;

  for (final offset in spacing.offsets.toList()..sort()) {
    result.writeln(source.substring(start, offset));
    start = offset;
  }

  result.write(source.substring(start));

  return result.toString();
}

Future<void> main(List<String> args) async {
  final check = args.contains('--check');
  final sdk = await Process.run(Platform.resolvedExecutable, [
    'format',
    if (check) ...['--output=none', '--set-exit-if-changed'],
    ...roots,
  ]);

  stdout.write(sdk.stdout);
  stderr.write(sdk.stderr);

  if (sdk.exitCode != 0) {
    exitCode = sdk.exitCode;

    return;
  }

  for (final root in roots) {
    final files = Directory(root).listSync(recursive: true, followLinks: false).whereType<File>();

    for (final file in files) {
      final path = file.path.replaceAll('\\', '/');

      if (!path.endsWith('.dart') || path.startsWith('lib/l10n/generated/')) {
        continue;
      }

      final source = file.readAsStringSync();
      final spaced = addSpacing(source);

      if (source == spaced) {
        continue;
      }

      if (check) {
        stderr.writeln('Missing blank lines in $path. Run dart run tool/format.dart');
        exitCode = 1;
      } else {
        file.writeAsStringSync(spaced);
        stdout.writeln('Spaced $path');
      }
    }
  }
}
