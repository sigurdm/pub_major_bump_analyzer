import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'models.dart';

/// Checks whether a collection of AST metadata annotations contains `@deprecated` or `@Deprecated`.
bool hasDeprecatedAnnotation(NodeList<Annotation> metadata) {
  for (final meta in metadata) {
    final name = meta.name.name;
    if (name == 'deprecated' || name == 'Deprecated') {
      return true;
    }
  }
  return false;
}

/// Extracts all publicly exported symbols and members from a map of library files.
///
/// [libFiles] maps relative file paths (e.g. `lib/foo.dart`) to their source code content.
///
/// Preconditions: [libFiles] must not be empty.
/// It is an error if [libFiles] is empty.
Map<String, SymbolInfo> extractPublicSymbols(Map<String, String> libFiles) {
  if (libFiles.isEmpty) {
    throw ArgumentError.value(
        libFiles, 'libFiles', 'Library files map must not be empty.');
  }

  final symbols = <String, SymbolInfo>{};

  // Find all public entry points (lib/*.dart not in lib/src/)
  final publicFiles = <String>{};
  for (final path in libFiles.keys) {
    if (!path.startsWith('lib/src/')) {
      publicFiles.add(path);
    }
  }

  // Follow exports & parts
  final queue = List<String>.from(publicFiles);
  final visited = Set<String>.from(publicFiles);

  while (queue.isNotEmpty) {
    final currentPath = queue.removeLast();
    final content = libFiles[currentPath];
    if (content == null) continue;

    CompilationUnit unit;
    try {
      unit = parseString(content: content, throwIfDiagnostics: false).unit;
    } catch (_) {
      continue;
    }

    for (final directive in unit.directives) {
      if (directive is ExportDirective) {
        final uri = directive.uri.stringValue;
        if (uri != null &&
            !uri.startsWith('package:') &&
            !uri.startsWith('dart:')) {
          final resolved = Uri.parse(currentPath).resolve(uri).toString();
          if (libFiles.containsKey(resolved) && visited.add(resolved)) {
            queue.add(resolved);
          }
        }
      } else if (directive is PartDirective) {
        final uri = directive.uri.stringValue;
        if (uri != null &&
            !uri.startsWith('package:') &&
            !uri.startsWith('dart:')) {
          final resolved = Uri.parse(currentPath).resolve(uri).toString();
          if (libFiles.containsKey(resolved) && visited.add(resolved)) {
            queue.add(resolved);
          }
        }
      }
    }
  }

  if (visited.isEmpty) {
    visited.addAll(libFiles.keys.where((p) => !p.startsWith('lib/src/')));
  }

  // Extract declarations
  for (final path in visited) {
    final content = libFiles[path];
    if (content == null) continue;

    CompilationUnit unit;
    try {
      unit = parseString(content: content, throwIfDiagnostics: false).unit;
    } catch (_) {
      continue;
    }

    for (final decl in unit.declarations) {
      if (decl is ClassDeclaration) {
        final className = decl.name.lexeme;
        if (className.startsWith('_')) continue;
        final isClassDep = hasDeprecatedAnnotation(decl.metadata);
        symbols['class:$className'] = SymbolInfo(
          id: 'class:$className',
          isDeprecated: isClassDep,
        );

        for (final member in decl.members) {
          if (member is MethodDeclaration) {
            final mName = member.name.lexeme;
            if (mName.startsWith('_')) continue;
            symbols['method:$className.$mName'] = SymbolInfo(
              id: 'method:$className.$mName',
              isDeprecated:
                  isClassDep || hasDeprecatedAnnotation(member.metadata),
            );
          } else if (member is ConstructorDeclaration) {
            final cName = member.name?.lexeme ?? 'new';
            if (cName.startsWith('_')) continue;
            symbols['constructor:$className.$cName'] = SymbolInfo(
              id: 'constructor:$className.$cName',
              isDeprecated:
                  isClassDep || hasDeprecatedAnnotation(member.metadata),
            );
          } else if (member is FieldDeclaration) {
            for (final variable in member.fields.variables) {
              final fName = variable.name.lexeme;
              if (fName.startsWith('_')) continue;
              symbols['field:$className.$fName'] = SymbolInfo(
                id: 'field:$className.$fName',
                isDeprecated:
                    isClassDep || hasDeprecatedAnnotation(member.metadata),
              );
            }
          }
        }
      } else if (decl is EnumDeclaration) {
        final enumName = decl.name.lexeme;
        if (enumName.startsWith('_')) continue;
        final isEnumDep = hasDeprecatedAnnotation(decl.metadata);
        symbols['enum:$enumName'] = SymbolInfo(
          id: 'enum:$enumName',
          isDeprecated: isEnumDep,
        );
        for (final constant in decl.constants) {
          final cName = constant.name.lexeme;
          if (cName.startsWith('_')) continue;
          symbols['enumConst:$enumName.$cName'] = SymbolInfo(
            id: 'enumConst:$enumName.$cName',
            isDeprecated:
                isEnumDep || hasDeprecatedAnnotation(constant.metadata),
          );
        }
      } else if (decl is MixinDeclaration) {
        final mixinName = decl.name.lexeme;
        if (mixinName.startsWith('_')) continue;
        final isMixinDep = hasDeprecatedAnnotation(decl.metadata);
        symbols['mixin:$mixinName'] = SymbolInfo(
          id: 'mixin:$mixinName',
          isDeprecated: isMixinDep,
        );
        for (final member in decl.members) {
          if (member is MethodDeclaration) {
            final mName = member.name.lexeme;
            if (mName.startsWith('_')) continue;
            symbols['method:$mixinName.$mName'] = SymbolInfo(
              id: 'method:$mixinName.$mName',
              isDeprecated:
                  isMixinDep || hasDeprecatedAnnotation(member.metadata),
            );
          }
        }
      } else if (decl is ExtensionDeclaration) {
        final extName = decl.name?.lexeme;
        if (extName != null && !extName.startsWith('_')) {
          final isExtDep = hasDeprecatedAnnotation(decl.metadata);
          symbols['extension:$extName'] = SymbolInfo(
            id: 'extension:$extName',
            isDeprecated: isExtDep,
          );
        }
      } else if (decl is FunctionDeclaration) {
        final fnName = decl.name.lexeme;
        if (fnName.startsWith('_')) continue;
        symbols['function:$fnName'] = SymbolInfo(
          id: 'function:$fnName',
          isDeprecated: hasDeprecatedAnnotation(decl.metadata),
        );
      } else if (decl is TopLevelVariableDeclaration) {
        for (final variable in decl.variables.variables) {
          final varName = variable.name.lexeme;
          if (varName.startsWith('_')) continue;
          symbols['topLevelVar:$varName'] = SymbolInfo(
            id: 'topLevelVar:$varName',
            isDeprecated: hasDeprecatedAnnotation(decl.metadata),
          );
        }
      } else if (decl is GenericTypeAlias) {
        final typeName = decl.name.lexeme;
        if (typeName.startsWith('_')) continue;
        symbols['typedef:$typeName'] = SymbolInfo(
          id: 'typedef:$typeName',
          isDeprecated: hasDeprecatedAnnotation(decl.metadata),
        );
      }
    }
  }

  return symbols;
}
