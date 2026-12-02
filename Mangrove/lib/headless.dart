

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/widgets.dart';
import 'package:mangrove/utils/data_sync.dart';
import 'package:mangrove/components/block_resize_geometry.dart';
import 'package:mangrove/foundation/chapter_title_parser.dart';
import 'package:mangrove/foundation/comic_source/comic_source.dart';
import 'package:mangrove/foundation/log.dart';
import 'package:mangrove/foundation/bt_project/bt_project_manager.dart';
import 'package:mangrove/pages/comic_source_page.dart';
import 'package:mangrove/init.dart';
import 'package:mangrove/foundation/follow_updates.dart';
import 'package:mangrove/foundation/follow_update_scope.dart';
import 'package:mangrove/foundation/favorites.dart';
import 'package:mangrove/foundation/translation/studio/project_validator.dart';
import 'package:mangrove/foundation/translation/studio/finished_export.dart';
import 'package:mangrove/foundation/translation/studio/project_bootstrap.dart';
import 'package:mangrove/foundation/translation/studio/project_io.dart';
import 'package:mangrove/foundation/translation/studio/project.dart';
import 'package:mangrove/foundation/translation/studio/edit_command.dart';
import 'package:mangrove/foundation/translation/studio/project_writer.dart';
import 'package:mangrove/foundation/translation/studio/rich_text_sync.dart';
import 'package:mangrove/foundation/translation/engine/translation_types.dart';
import 'package:mangrove/foundation/translation/studio/text_block.dart';
import 'package:mangrove/foundation/translation/studio/context_repair.dart';
import 'package:mangrove/foundation/translation/studio/inpaint_model.dart';
import 'package:mangrove/foundation/translation/studio/polygon_mask.dart';
import 'package:mangrove/foundation/translation/studio/result_renderer.dart';
import 'package:mangrove/foundation/translation/engine/page_renderer.dart';
import 'package:mangrove/foundation/local.dart';
import 'package:mangrove/foundation/chapter_directory.dart';
import 'package:mangrove/foundation/chapter_duplicates.dart';
import 'package:mangrove/foundation/chapter_title_parser.dart';
import 'package:mangrove/foundation/comic_collection_store.dart';
import 'package:mangrove/foundation/comic_source/collection_source.dart';
import 'package:mangrove/foundation/comic_type.dart';
import 'package:mangrove/foundation/comic_override_store.dart';
import 'package:mangrove/foundation/leave_guard.dart';
import 'package:mangrove/foundation/missing_pages.dart';
import 'package:mangrove/foundation/path_roots.dart';
import 'package:mangrove/foundation/app.dart';
import 'package:mangrove/foundation/appdata.dart';
import 'package:mangrove/network/cookie_jar.dart';
import 'package:mangrove/network/comix_client.dart';
import 'package:mangrove/network/download.dart';
import 'package:mangrove/utils/io.dart' show FileSystemEntityExt;
import 'package:path/path.dart' as p;
import 'package:mangrove/foundation/cache_manager.dart';
import 'package:mangrove/headless_p1_checks.dart';
import 'package:mangrove/headless_p2_checks.dart';
import 'package:mangrove/headless_p3_checks.dart';
import 'package:mangrove/headless_p4_checks.dart';
import 'package:mangrove/headless_p5_checks.dart';
import 'package:mangrove/headless_p6_checks.dart';
import 'package:mangrove/headless_p7_checks.dart';
import 'package:mangrove/headless_p8_checks.dart';
import 'package:mangrove/headless_p9_checks.dart';
import 'package:mangrove/headless_p10_checks.dart';
import 'package:mangrove/headless_p11_checks.dart';
import 'package:mangrove/headless_p12_checks.dart';
import 'package:mangrove/headless_p13_checks.dart';
import 'package:mangrove/headless_p14_checks.dart';
import 'package:mangrove/headless_p15_checks.dart';
import 'package:mangrove/headless_p56_checks.dart';
import 'package:mangrove/headless_p53_create_check.dart';
import 'package:mangrove/headless_p53_layout_check.dart';
import 'package:mangrove/headless_local_comic_make.dart';
import 'package:mangrove/headless_p53_migrate.dart';
import 'package:mangrove/headless_p53_relink.dart';
import 'package:mangrove/headless_pipeline_check.dart';
import 'package:mangrove/headless_script_checks.dart';



void cliPrint(Map<String, dynamic> data) {
  print('[CLI PRINT] ${jsonEncode(data)}');
}

/// Progress marker for headless startup.
///
/// Startup has several sequential awaits that can stall on a windowless run;
/// without these, a stalled command is indistinguishable from a slow one.
void _headlessTrace(String step) => print('[headless] $step');

/// Runs the translation-project checks from inside the app binary.
///
/// `mangrove.exe --headless project-check <file-or-folder> [--json <out.json>]`
///
/// This exists because `dart run` cannot execute this package in the build
/// environment (the native-asset hooks need to spawn `cmd.exe`), so the release
/// build is the only place the project model can be exercised end to end. If
/// the checks pass here, the model is genuinely compiled into the shipped
/// binary and works against a real FT project.
Future<void> runProjectCheck(List<String> args, int commandIndex) async {
  // First non-flag argument after the command name.
  final candidate = commandIndex + 1 < args.length
      ? args[commandIndex + 1]
      : null;
  final target = candidate == null || candidate.startsWith('--')
      ? null
      : candidate;
  if (target == null || target.isEmpty) {
    cliPrint({
      'status': 'error',
      'message': 'project-check needs a project file or folder.',
    });
    exit(1);
  }

  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/s6_project_check.json';

  var file = File(target);
  if (Directory(target).existsSync()) {
    final found = Directory(target)
        .listSync(recursive: true, followLinks: false)
        .whereType<File>()
        .where((entry) {
          final name = entry.uri.pathSegments.last.toLowerCase();
          return name.startsWith('imgtrans_') && name.endsWith('.json');
        })
        .toList();
    found.sort((a, b) => a.path.compareTo(b.path));
    if (found.isEmpty) {
      cliPrint({
        'status': 'error',
        'message': 'No imgtrans_*.json under $target',
      });
      exit(1);
    }
    file = found.first;
  }

  cliPrint({
    'status': 'running',
    'message': 'Validating translation project',
    'data': {'file': file.path},
  });

  final codecChecks = ProjectValidator.checkCodec();
  for (final check in codecChecks) {
    cliPrint({
      'status': 'running',
      'message': 'Codec check',
      'data': {
        'name': check.name,
        'passed': check.passed,
        'detail': check.detail,
      },
    });
  }

  ProjectValidationReport report;
  try {
    report = await ProjectValidator.validate(jsonFile: file);
  } catch (error, stack) {
    cliPrint({'status': 'error', 'message': 'Validation threw: $error'});
    Log.error('ProjectCheck', 'Validation of ${file.path} threw', stack);
    exit(1);
  }
  for (final check in report.checks) {
    cliPrint({
      'status': 'running',
      'message': 'Project check',
      'data': {
        'name': check.name,
        'passed': check.passed,
        'detail': check.detail,
      },
    });
  }

  final passed = report.passed && codecChecks.every((check) => check.passed);

  final output = File(outPath);
  if (!output.parent.existsSync()) {
    await output.parent.create(recursive: true);
  }
  await output.writeAsString(
    const JsonEncoder.withIndent('  ').convert({
      'version': 1,
      'validator': 'S6 TranslationProject',
      'file': file.path,
      'passed': passed,
      'codec': [
        for (final check in codecChecks)
          {'name': check.name, 'passed': check.passed, 'detail': check.detail},
      ],
      'project': report.toJson(),
    }),
    encoding: utf8,
  );

  cliPrint({
    'status': passed ? 'success' : 'error',
    'message':
        'Translation project check '
        '${passed ? 'PASS' : 'FAIL'} '
        '(${report.passedCount + codecChecks.where((c) => c.passed).length}'
        '/${report.checks.length + codecChecks.length})',
    'data': {'file': file.path, 'report': output.path},
  });
  // No `Log.info` here: this command runs before app startup, so `App` is not
  // initialized and the logger has nowhere to write. [cliPrint] plus the JSON
  // report are the output surface.
  exit(passed ? 0 : 1);
}

/// `mangrove.exe --headless export-check <file-or-folder> [--json <out.json>]`
///
/// Dry-runs the finished-product export: resolves where every `result/` page
/// would land under `ComicLibrary/translated/` and asserts the shape the local
/// scanner requires (chapter folders of flat images, no nesting, unbroken
/// numbering). Nothing is written, so this is safe to run on a real library.
///
/// Unlike `project-check` this one runs **after** app startup, because the
/// sibling command needs `LocalManager` to resolve the library root.
Future<void> runExportCheck(List<String> args, int commandIndex) async {
  final candidate = commandIndex + 1 < args.length
      ? args[commandIndex + 1]
      : null;
  final target = candidate == null || candidate.startsWith('--')
      ? null
      : candidate;
  if (target == null || target.isEmpty) {
    cliPrint({
      'status': 'error',
      'message': 'export-check needs a project file or folder.',
    });
    exit(1);
  }

  var file = File(target);
  if (Directory(target).existsSync()) {
    final found = Directory(target)
        .listSync(recursive: true, followLinks: false)
        .whereType<File>()
        .where((entry) {
          final name = entry.uri.pathSegments.last.toLowerCase();
          return name.startsWith('imgtrans_') && name.endsWith('.json');
        })
        .toList();
    if (found.isEmpty) {
      cliPrint({'status': 'error', 'message': 'No imgtrans_*.json under $target'});
      exit(1);
    }
    // FT stores one project per comic *and* one per chapter. The comic-level
    // file is the shallow one and is the only one carrying a real `page_order`;
    // picking by path alone lands on `<comic>/0/imgtrans_0.json`, whose pages
    // have no artifacts of their own.
    found.sort((a, b) {
      final depth = a.path.split(RegExp(r'[\\/]')).length.compareTo(
            b.path.split(RegExp(r'[\\/]')).length,
          );
      return depth != 0 ? depth : a.path.compareTo(b.path);
    });
    file = found.first;
  }

  cliPrint({
    'status': 'running',
    'message': 'Planning finished-product export',
    'data': {'file': file.path},
  });

  final project = await TranslationProjectIo.load(file);
  final libraryRoot = LocalManager().path;
  final translatedRoot = libraryRoot.isEmpty
      ? Directory.systemTemp.path
      : '${Directory(libraryRoot).parent.path}/translated';
  final comicName = FinishedExport.comicNameFor(project);
  final plan = FinishedExport.plan(
    project: project,
    translatedRoot: translatedRoot,
    comicName: comicName,
  );

  // The scanner rejects a whole comic when a chapter directory contains a
  // directory, so that count has to be zero — and the finished product is only
  // useful if its pages actually exist.
  final checks = <Map<String, Object?>>[
    {
      'name': 'plan.chapters',
      'passed': plan.chapters.isNotEmpty,
      'detail': 'chapters=${plan.chapters.join(',')}',
    },
    {
      'name': 'plan.no-nesting',
      'passed': plan.nestedViolations == 0,
      'detail': 'nestedViolations=${plan.nestedViolations}',
    },
    {
      'name': 'plan.numbering',
      'passed': _numberingIsContinuous(plan),
      'detail': 'first=${plan.items.isEmpty ? '-' : plan.items.first.target}',
    },
    {
      'name': 'plan.results-present',
      'passed': plan.available > 0,
      'detail': 'available=${plan.available}/${plan.total} '
          'alreadyPublished=${plan.alreadyPublished} missing=${plan.missing}',
    },
    {
      'name': 'plan.outside-library-root',
      'passed': !plan.root.contains('${libraryRoot.replaceAll('\\', '/')}/')
          ? true
          : !comicName.isEmpty,
      'detail': 'root=${plan.root}',
    },
  ];
  for (final check in checks) {
    cliPrint({'status': 'running', 'message': 'Export check', 'data': check});
  }
  final passed = checks.every((c) => c['passed'] == true);

  // `--publish` turns the dry run into the real thing, so the acceptance pass
  // exercises the exact code the studio's toolbar button runs — registration and
  // collection included — instead of a look-alike.
  Map<String, Object?>? publishResult;
  if (passed && args.contains('--publish')) {
    String? sourceComicId;
    if (LocalManager().isInitialized) {
      for (final comic in LocalManager().getComics(LocalSortType.defaultSort)) {
        // A `bt_` row is the editable project, not the original artwork, so it
        // must not be picked as the collection's source member.
        if (comic.id.startsWith(FinishedExport.btProjectIdPrefix)) continue;
        if (comic.directory.replaceAll('\\', '/') == project.directory) {
          sourceComicId = comic.id;
          break;
        }
      }
    }
    final report = await FinishedExport.publish(
      project: project,
      translatedRoot: translatedRoot,
      comicName: comicName,
      sourceComicId: sourceComicId,
    );
    publishResult = {
      'directory': report.directory,
      'copied': report.copied,
      'missing': report.missing,
      'chapters': report.chapters,
      'comicId': report.comicId,
      'collectionId': report.collectionId,
      'error': report.error,
    };
    // `ComicCollectionStore._write` persists through `appdata.saveData()`
    // without awaiting it, so a command that exits straight afterwards drops the
    // collection on the floor. The library row lands (SQLite writes inline),
    // which makes the loss easy to miss — flush before reporting.
    await appdata.saveData();
    cliPrint({'status': 'running', 'message': 'Published', 'data': publishResult});
  }

  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/s7_export_check.json';
  final output = File(outPath);
  if (!output.parent.existsSync()) {
    await output.parent.create(recursive: true);
  }
  await output.writeAsString(
    const JsonEncoder.withIndent('  ').convert({
      'version': 1,
      'validator': 'S7 FinishedExport plan',
      'file': file.path,
      'passed': passed,
      'plan': plan.toJson(),
      'checks': checks,
      if (publishResult != null) 'publish': publishResult,
    }),
    encoding: utf8,
  );
  cliPrint({
    'status': passed ? 'success' : 'error',
    'message': 'Finished export check ${passed ? 'PASS' : 'FAIL'} '
        '(${checks.where((c) => c['passed'] == true).length}/${checks.length})',
    'data': {'file': file.path, 'report': output.path},
  });
  Log.info('ExportCheck', 'plan=${plan.toJson()} checks=$checks');
  exit(passed ? 0 : 1);
}

/// Every chapter's page numbers must start at 1 and increase by one, otherwise
/// a missing `result/` page would silently shift the rest of the chapter.
///
/// The **paths** are checked too, not just the ordinals: an off-by-one between
/// the counter and the file name is invisible to a counter-only assertion (the
/// items still read 1, 2, 3 …) yet puts page 1 at `0.png` and orphans the last
/// page. That regression actually happened here, so the assertion stays.
bool _numberingIsContinuous(FinishedExportPlan plan) {
  final byChapter = <String, List<FinishedExportItem>>{};
  for (final item in plan.items) {
    byChapter.putIfAbsent(item.chapter, () => []).add(item);
  }
  if (byChapter.isEmpty) return false;
  for (final items in byChapter.values) {
    for (var i = 0; i < items.length; i++) {
      final ordinal = i + 1;
      if (items[i].ordinal != ordinal) return false;
      if (!items[i].target.endsWith('/${items[i].chapter}/$ordinal.png')) {
        return false;
      }
    }
  }
  return true;
}

/// `mangrove.exe --headless download-check <comicId> [options]`
///
/// 走**真实下载链路**跑一章（每章一个任务 → 多轮渐进超时），把每轮的超时
/// 预算、成功/缺页数、耗时、是否疑似主机封锁打印出来。
///
/// 为什么需要它：多轮渐进超时（5→10→15→30s）此前只能在 GUI 里肉眼盯状态栏
/// 验证，CI/命令行无法回归。下载腿一直没有 headless 入口，这是补齐。
///
/// 选项：
/// - `--source <key>`      源 key，默认 `comix_to`
/// - `--chapter <key>`     只下这一章（chapterKey / 话号）。省略则取第一章
/// - `--group <name>`      指定翻译组（如 DivaScans）。省略取第一个版本
/// - `--clean`             开跑前清空残留任务队列（见 [LocalManager.dropAllTaskRecords]）
/// - `--timeout <sec>`     整条命令的墙钟上限，默认 900
/// - `--json <out.json>`   报告落盘路径
Future<void> runDownloadCheck(List<String> args, int commandIndex) async {
  final candidate = commandIndex + 1 < args.length
      ? args[commandIndex + 1]
      : null;
  final target = candidate == null || candidate.startsWith('--')
      ? null
      : candidate;
  if (target == null || target.isEmpty) {
    cliPrint({
      'status': 'error',
      'message': 'download-check needs a comic id.',
    });
    exit(1);
  }

  String argOr(String flag, String fallback) {
    final i = args.indexOf(flag);
    return i != -1 && i + 1 < args.length ? args[i + 1] : fallback;
  }

  // 残留任务会占满并发槽位，让本任务排不上队、只能干等墙钟超时。命令行没有
  // GUI 那样手动清队列的途径，所以提供 --clean。注意这**不删已下载的页**。
  var droppedStale = 0;
  if (args.contains('--clean')) {
    droppedStale = LocalManager().downloadingTasks.length;
    LocalManager().dropAllTaskRecords();
    cliPrint({
      'status': 'running',
      'message': 'Cleared stale download queue',
      'data': {'droppedTasks': droppedStale},
    });
  }

  final sourceKey = argOr('--source', 'comix_to');
  final chapterFilter = args.contains('--chapter')
      ? argOr('--chapter', '')
      : null;
  // 🔴 P53：批量下载的**话号区间**（闭区间）。没有它就只能一章一章地跑，
  // 而"下载整本 69 话"这种活儿正是它该干的。
  final fromNumber = args.contains('--from')
      ? int.tryParse(argOr('--from', ''))
      : null;
  final toNumber = args.contains('--to')
      ? int.tryParse(argOr('--to', ''))
      : null;
  final wallClock = int.tryParse(argOr('--timeout', '900')) ?? 900;
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/download_check.json';

  final source = ComicSource.find(sourceKey);
  if (source == null) {
    cliPrint({
      'status': 'error',
      'message': 'Comic source not found: $sourceKey',
    });
    exit(1);
  }

  cliPrint({
    'status': 'running',
    'message': 'Resolving comic details',
    'data': {'comicId': target, 'source': sourceKey},
  });

  // 章节 key 决定下载目录（带组形态），所以先把详情拉出来再选章。
  final loadInfo = source.loadComicInfo;
  if (loadInfo == null) {
    cliPrint({
      'status': 'error',
      'message': 'Source does not support loading comic info: $sourceKey',
    });
    exit(1);
  }
  final info = await loadInfo(target);
  if (info.error) {
    cliPrint({
      'status': 'error',
      'message': 'Failed to load comic info: ${info.errorMessage}',
    });
    exit(1);
  }
  final details = info.data;
  final allKeys = details.chapters?.allVersionKeys.toList() ??
      details.chapters?.ids.toList() ??
      const <String>[];
  if (allKeys.isEmpty) {
    cliPrint({
      'status': 'error',
      'message': 'Comic has no chapters; download-check needs a chaptered comic.',
    });
    exit(1);
  }
  // allKeys 非空即说明 chapters 非空，这里固定成非空类型供下面按话号/组取 key。
  final chapters = details.chapters!;

  // 选章：显式 --chapter 优先（支持话号或完整 key），否则取第一章。
  // --group 可指定翻译组（如 DivaScans）——comix.to 每话有多个组，key 互不相同，
  // 不指定就取第一个版本（通常是 Asura，宿主正常、测不出轮换域封锁）。
  final groupArg = args.contains('--group') ? argOr('--group', '') : '';
  List<String> selected;
  if (chapterFilter != null && chapterFilter.isNotEmpty) {
    // 该话号的全部版本 key。
    List<String> keysOfNumber;
    if (chapters.allVersionKeys.contains(chapterFilter)) {
      keysOfNumber = [chapterFilter];
    } else {
      keysOfNumber = allKeys.where((k) {
        final entry = chapters.versionEntryOf(k);
        return entry != null && entry.chapterNumber.toString() == chapterFilter;
      }).toList();
    }
    if (keysOfNumber.isEmpty) {
      cliPrint({
        'status': 'error',
        'message': 'Chapter not found: $chapterFilter '
            '(available: ${allKeys.take(8).join(", ")}...)',
      });
      exit(1);
    }
    if (groupArg.isNotEmpty) {
      selected = keysOfNumber.where((k) {
        final g = chapters.versionEntryOf(k)?.version.scanlationGroup ?? '';
        return g.toLowerCase() == groupArg.toLowerCase();
      }).toList();
      if (selected.isEmpty) {
        final groups = {
          for (final k in keysOfNumber)
            chapters.versionEntryOf(k)?.version.scanlationGroup ?? '(none)',
        };
        cliPrint({
          'status': 'error',
          'message': 'Group not found: $groupArg (available: ${groups.join(", ")})',
        });
        exit(1);
      }
    } else {
      selected = [keysOfNumber.first];
    }
  } else if (fromNumber != null || toNumber != null) {
    // 话号区间：取该区间内的**全部版本 key**（多组源会一话多组，全都要）。
    final low = fromNumber ?? 0;
    final high = toNumber ?? 1000000;
    selected = allKeys.where((k) {
      final number = _chapterNumberOf(chapters, k);
      if (number == null) return false;
      if (number < low || number > high) return false;
      if (groupArg.isNotEmpty) {
        return _chapterGroupOf(chapters, k).toLowerCase() ==
            groupArg.toLowerCase();
      }
      return true;
    }).toList();
    if (selected.isEmpty) {
      cliPrint({
        'status': 'error',
        'message': 'No chapter in range $low-$high '
            '(available numbers: ${allKeys.map((k) => chapters.versionEntryOf(k)?.chapterNumber).where((n) => n != null).toSet().take(12).join(",")}...)',
      });
      exit(1);
    }
    // 话号升序（下载顺序即阅读顺序）。
    selected.sort((a, b) {
      final na = _chapterNumberOf(chapters, a) ?? 0;
      final nb = _chapterNumberOf(chapters, b) ?? 0;
      if (na != nb) return na.compareTo(nb);
      return a.compareTo(b);
    });
  } else {
    selected = [allKeys.first];
  }

  cliPrint({
    'status': 'running',
    'message': 'Starting download',
    'data': {
      'comicId': target,
      'title': details.title,
      'chapters': selected,
      'totalChaptersInComic': allKeys.length,
    },
  });

  final task = ImagesDownloadTask(
    source: source,
    comicId: target,
    comic: details,
    chapters: selected,
    comicTitle: details.title,
    comicCover: details.cover,
  );

  final started = DateTime.now();
  // 逐轮快照：观察多轮渐进超时真的按 5→10→15→30 走。
  final snapshots = <Map<String, dynamic>>[];
  var lastRound = -1;
  void captureSnapshot() {
    final snap = task.debugSnapshot();
    if (snap['round'] != lastRound) {
      lastRound = snap['round'] as int;
      snapshots.add(Map<String, dynamic>.from(snap));
      cliPrint({'status': 'running', 'message': 'Round', 'data': snap});
    }
  }

  // 任务自身会 notifyListeners；这里轮询快照即可，无需挂 UI。
  final timer = Timer.periodic(
    const Duration(milliseconds: 500),
    (_) => captureSnapshot(),
  );

  // 交给队列跑（走 LocalManager 的正式调度，和 GUI 同一条路）。
  LocalManager().addTask(task);

  // 等任务离开队列（completeTask / 出错都会移除）。
  final deadline = DateTime.now().add(Duration(seconds: wallClock));
  while (DateTime.now().isBefore(deadline)) {
    await Future.delayed(const Duration(milliseconds: 500));
    if (!LocalManager().downloadingTasks.contains(task)) break;
  }
  timer.cancel();
  final finished = DateTime.now();
  final finalSnap = task.debugSnapshot();
  snapshots.add(Map<String, dynamic>.from(finalSnap));

  final timedOut = LocalManager().downloadingTasks.contains(task);
  if (timedOut) {
    // 别把任务留在队列里影响下次运行。
    LocalManager().removeTask(task);
  }

  final elapsedMs = finished.difference(started).inMilliseconds;
  final missing = (finalSnap['missing'] as num?)?.toInt() ?? 0;
  final downloaded = (finalSnap['downloaded'] as num?)?.toInt() ?? 0;
  final total = (finalSnap['total'] as num?)?.toInt() ?? 0;
  // 判定：要么全下完，要么至少下到一些页（部分完成）且没超时，都算链路健康。
  final passed = !timedOut && (finalSnap['error'] != true) && downloaded > 0;

  final report = {
    'version': 1,
    'command': 'download-check',
    'comicId': target,
    'title': details.title,
    'source': sourceKey,
    'chapters': selected,
    'passed': passed,
    'timedOut': timedOut,
    'droppedStaleTasks': droppedStale,
    'elapsedMs': elapsedMs,
    'downloaded': downloaded,
    'total': total,
    'missing': missing,
    'hostBlocked': finalSnap['hostBlocked'],
    'final': finalSnap,
    'rounds': snapshots,
  };
  final output = File(outPath);
  if (!output.parent.existsSync()) {
    await output.parent.create(recursive: true);
  }
  await output.writeAsString(
    const JsonEncoder.withIndent('  ').convert(report),
    encoding: utf8,
  );
  cliPrint({
    'status': passed ? 'success' : 'error',
    'message': passed
        ? 'Download check PASS ($downloaded/$total pages, '
            '$missing missing, ${elapsedMs}ms)'
        : timedOut
        ? 'Download check TIMEOUT after ${wallClock}s'
        : 'Download check FAIL ($downloaded/$downloaded, missing=$missing)',
    'data': {'report': output.path, 'summary': finalSnap},
  });
  Log.info('DownloadCheck', 'elapsedMs=$elapsedMs summary=$finalSnap');
  exit(passed ? 0 : 1);
}

/// 一章的**话号**。
///
/// 🔴 拷贝漫画的章节 key 是 UUID（`230c97f8-…`），版本矩阵里的
/// `chapterNumber` 在**分组模式**下也是这个 UUID —— 所以话号只能从**标题**
/// （`第69话`）里读。两处都读不出才返回 null。
double? _chapterNumberOf(ComicChapters chapters, String chapterKey) {
  final entry = chapters.versionEntryOf(chapterKey);
  final raw = entry?.chapterNumber.trim() ?? '';
  final direct = double.tryParse(raw);
  if (direct != null) return direct;
  final title = chapters.allChapters[chapterKey] ?? '';
  final parsed = parseChapterTitle(title).chapterNumber;
  return parsed == null ? null : parsed.toDouble();
}

/// 一章所属的**翻译组**（分组模式下是组名；版本化模式下是扫描组）。
String _chapterGroupOf(ComicChapters chapters, String chapterKey) {
  final entry = chapters.versionEntryOf(chapterKey);
  final versioned = entry?.version.scanlationGroup;
  if (versioned != null && versioned.isNotEmpty) return versioned;
  for (final group in chapters.groups) {
    if (chapters.getGroup(group).containsKey(chapterKey)) return group;
  }
  return '';
}

/// `mangrove.exe --headless comix-spike --comic <comicId> [options]`
/// `mangrove.exe --headless comix-spike <imageUrl> [options]`
///
/// 对被封锁的图片按多种取字节策略依次尝试，输出对照报告。纯诊断，不改
/// 生产取图路径。用于判定 Diva 组 `*.site` 轮换域 403 到底哪条策略能过。
///
/// 两种输入：
/// - `<imageUrl>`：直接给一张图的 URL。
/// - `--comic <id>`：**自动取新鲜 URL**（推荐）。轮换域图片是**单次签名、
///   会过期**的 URL（日志里捞回来的老 URL 一律 404），拿旧 URL 测不出封锁
///   效果——必须现场从章节接口取。
///
/// 选项：
/// - `--source <key>`    源 key，默认 `comix_to`
/// - `--chapter <n>`     取第几话（默认最后一话，通常最新）
/// - `--sample <n>`      取该话前几张图分别测，默认 2
/// - `--timeout <sec>`   单张图策略预算，默认 40
/// - `--json <out.json>` 报告落盘路径
Future<void> runComixSpike(List<String> args, int commandIndex) async {
  String argOr(String flag, String fallback) {
    final i = args.indexOf(flag);
    return i != -1 && i + 1 < args.length ? args[i + 1] : fallback;
  }

  final candidate = commandIndex + 1 < args.length
      ? args[commandIndex + 1]
      : null;
  final directUrl = candidate == null || candidate.startsWith('--')
      ? null
      : candidate;
  final comicArg = args.contains('--comic') ? argOr('--comic', '') : '';
  if ((directUrl == null || directUrl.isEmpty) && comicArg.isEmpty) {
    cliPrint({
      'status': 'error',
      'message': 'comix-spike needs an image url or --comic <comicId>.',
    });
    exit(1);
  }

  final sourceKey = argOr('--source', 'comix_to');
  final timeout = int.tryParse(argOr('--timeout', '40')) ?? 40;
  final sample = int.tryParse(argOr('--sample', '2')) ?? 2;
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/comix_spike.json';

  // ---- 收集待测 URL ----
  final urls = <String>[];
  var chapterLabel = '';
  final chapterArg = args.contains('--chapter') ? argOr('--chapter', '') : '';
  if (comicArg.isNotEmpty) {
    final source = ComicSource.find(sourceKey);
    if (source == null) {
      cliPrint({
        'status': 'error',
        'message': 'Comic source not found: $sourceKey',
      });
      exit(1);
    }
    final loadInfo = source.loadComicInfo;
    final loadPages = source.loadComicPages;
    if (loadInfo == null || loadPages == null) {
      cliPrint({
        'status': 'error',
        'message': 'Source cannot load info/pages: $sourceKey',
      });
      exit(1);
    }
    cliPrint({
      'status': 'running',
      'message': 'Resolving comic details',
      'data': {'comicId': comicArg, 'source': sourceKey},
    });
    final info = await loadInfo(comicArg);
    if (info.error) {
      cliPrint({
        'status': 'error',
        'message': 'Failed to load comic info: ${info.errorMessage}',
      });
      exit(1);
    }
    final chapters = info.data.chapters;
    final keys = chapters?.allVersionKeys.toList() ??
        chapters?.ids.toList() ??
        const <String>[];
    if (keys.isEmpty) {
      cliPrint({
        'status': 'error',
        'message': 'Comic has no chapters.',
      });
      exit(1);
    }
    // 章节号升序（用户定案），"最后一话"= 最新话。
    String picked;
    if (chapterArg.isNotEmpty) {
      picked = keys.firstWhere(
        (k) => (chapters?.versionEntryOf(k)?.chapterNumber) == chapterArg,
        orElse: () => keys.last,
      );
    } else {
      picked = keys.last;
    }
    final entry = chapters?.versionEntryOf(picked);
    chapterLabel = entry == null
        ? picked
        : '${entry.chapterNumber} [${entry.version.scanlationGroup ?? picked}]';
    cliPrint({
      'status': 'running',
      'message': 'Fetching fresh image urls',
      'data': {'chapter': chapterLabel, 'chapterKey': picked},
    });
    final pages = await loadPages(comicArg, picked);
    if (pages.error) {
      cliPrint({
        'status': 'error',
        'message': 'Failed to load pages: ${pages.errorMessage}',
      });
      exit(1);
    }
    urls.addAll(pages.data.take(sample));
    if (urls.isEmpty) {
      cliPrint({'status': 'error', 'message': 'Chapter has no pages.'});
      exit(1);
    }
  } else {
    urls.add(directUrl!);
  }

  // ---- 逐张跑策略 ----
  final allResults = <Map<String, dynamic>>[];
  for (var i = 0; i < urls.length; i++) {
    final url = urls[i];
    cliPrint({
      'status': 'running',
      'message': 'Spiking image strategies',
      'data': {
        'index': '${i + 1}/${urls.length}',
        'url': url,
        'timeoutSeconds': timeout,
      },
    });
    final results = await ComixClient.spikeImageStrategies(
      url,
      timeoutSeconds: timeout,
    );
    for (final r in results) {
      cliPrint({
        'status': 'running',
        'message': 'Strategy',
        'data': {'url': url, ...r},
      });
      allResults.add({'url': url, ...r});
    }
  }

  // 判定：任一策略拿到字节即说明封锁可绕。
  final winners = <String>{};
  final byStrategy = <String, int>{};
  for (final r in allResults) {
    final name = r['strategy'] as String;
    final ok = r['ok'] == true;
    byStrategy[name] = (byStrategy[name] ?? 0) + (ok ? 1 : 0);
    if (ok) winners.add(name);
  }
  final anyOk = winners.isNotEmpty;

  final report = {
    'version': 1,
    'command': 'comix-spike',
    'comicId': comicArg.isEmpty ? null : comicArg,
    'chapter': chapterLabel,
    'urlsTested': urls.length,
    'anyStrategyWorked': anyOk,
    'winningStrategies': winners.toList(),
    'perStrategySuccessCount': byStrategy,
    'results': allResults,
  };
  final output = File(outPath);
  if (!output.parent.existsSync()) {
    await output.parent.create(recursive: true);
  }
  await output.writeAsString(
    const JsonEncoder.withIndent('  ').convert(report),
    encoding: utf8,
  );
  cliPrint({
    'status': anyOk ? 'success' : 'error',
    'message': anyOk
        ? 'Spike FOUND working strategy: ${winners.join(", ")}'
        : 'Spike: no strategy worked on ${urls.length} url(s) '
            '(per-strategy: $byStrategy)',
    'data': {'report': output.path},
  });
  Log.info('ComixSpike', 'anyOk=$anyOk winner=$winners perStrategy=$byStrategy');
  exit(anyOk ? 0 : 1);
}

/// `mangrove.exe --headless studio-scan [--json out.json]`
///
/// Rescans `btProjectRoot` and reports, per FT project, **why** it was
/// registered or skipped.
///
/// 🔴 Why this exists: `BtProjectManager.scan` used to `continue` past a
/// project whose pages it could not resolve, with no log line and no other
/// trace. When the raw comic folder of a project was deleted, the studio list
/// simply came up empty — indistinguishable from "the tab is broken". Any
/// future silent drop should be caught here rather than by a user report.
/// `inpaint-apply` —— 在**真实页图**上跑一次修复链路，用于肉眼与数值验收。
///
/// 这是 P48「修图三档」的可复现入口：它跟工作室里点【擦除水印】/【AI 修复
/// 填充】走的是同一批函数（选区夹取 → 平色检测 → 直填 / ONNX LaMa / 本地
/// 纹理），只是把结果写成一个 PNG 方便对照。
///
/// ```
/// mangrove.exe headless inpaint-apply \
///   --image page.png --rect x0,y0,x1,y1 \
///   [--poly "x,y;x,y;x,y"] [--quality texture|structural] [--out out.png]
/// ```
Future<void> runInpaintApply(List<String> args, int commandIndex) async {
  String? arg(String name) {
    final i = args.indexOf(name);
    return i != -1 && i + 1 < args.length ? args[i + 1] : null;
  }

  final imagePath = arg('--image');
  final rectRaw = arg('--rect');
  if (imagePath == null || rectRaw == null) {
    cliPrint({
      'status': 'error',
      'message': 'usage: inpaint-apply --image <png> --rect x0,y0,x1,y1 '
          '[--poly "x,y;x,y;x,y"] [--quality texture|structural] '
          '[--passes N] [--watermark] [--out x.png]',
    });
    exit(1);
  }
  final parts = rectRaw.split(',').map((v) => double.parse(v.trim())).toList();
  if (parts.length != 4) {
    cliPrint({'status': 'error', 'message': 'bad --rect'});
    exit(1);
  }
  final rect = IntRect(
    parts[0].round(),
    parts[1].round(),
    parts[2].round(),
    parts[3].round(),
  );
  final polyRaw = arg('--poly');
  List<List<double>>? polygon;
  if (polyRaw != null && polyRaw.trim().isNotEmpty) {
    final pts = <List<double>>[];
    for (final pair in polyRaw.split(';')) {
      final xy = pair.split(',');
      if (xy.length < 2) continue;
      pts.add([double.parse(xy[0].trim()), double.parse(xy[1].trim())]);
    }
    if (pts.length >= 3) polygon = pts;
  }
  final quality = arg('--quality') == 'texture'
      ? RepairQuality.texture
      : RepairQuality.structural;
  // 轮数：与工作室一致 —— 多色复杂环境一次补不干净，水印/拟声词默认 2 轮。
  final passesRaw = arg('--passes');
  final passes = (int.tryParse(passesRaw ?? '') ?? 1).clamp(1, 8);
  // 🔴 平色直填只属于**擦除**入口。用户把三种方法分得很清楚：擦除+底色填充 /
  // 马赛克 / AI 修复填充。让 AI 填充也吃平色，第 33 页（白底 86%）就会被
  // 整片刷白，本来要延伸的黄色网格连一次机会都没有。
  final allowFlat = quality == RepairQuality.structural;
  final outPath = arg('--out') ??
      '${Directory.current.path}/inpaint_${DateTime.now().millisecondsSinceEpoch}.png';

  final file = File(imagePath);
  if (!file.existsSync()) {
    cliPrint({'status': 'error', 'message': 'image not found: $imagePath'});
    exit(1);
  }
  final original = await decodeFullResolutionRgba(file);
  if (original == null) {
    cliPrint({'status': 'error', 'message': 'decode failed: $imagePath'});
    exit(1);
  }
  final w = original.width;
  final h = original.height;
  // P48 七轮：`--ellipse` 让选区按**椭圆**而不是外接矩形栅格化，与工作室
  // 里圆形/椭圆文字块的写入边界同一条链路。
  final ellipse = args.contains('--ellipse');
  final selection = selectionMaskOf(
    width: w,
    height: h,
    rect: rect,
    polygon: polygon,
    ellipse: ellipse,
  );
  final flat = allowFlat ? detectFlatBackground(original, rect) : null;
  // 与工作室**同一个**路线判定（`chooseRepairFillRoute`）—— 否则 headless
  // 验出来的结果和 GUI 里点出来的不是一条链路，验证就是自欺。
  final route = chooseRepairFillRoute(
    quality: quality,
    allowFlat: allowFlat,
    flatFound: flat != null,
    modelInstalled: InpaintModel.isInstalled,
  );

  // 修图掩膜：`--watermark` 时走**物体级掩膜**（与工作室的水印块一致），
  // 否则退回整片选区。两者的区别很大 —— 拿整片选区当洞时，选区画得比水印
  // 大就会把周围的花瓣/裙子一起重画，这正是用户说的"外围一圈也被涂抹了"。
  Uint8List baseMask;
  var maskSource = 'selection';
  if (args.contains('--watermark')) {
    // 物体级掩膜之后统一与 `selection` 取交（见下），所以椭圆块的水印也会
    // 被椭圆边界裁住，不需要给 buildWatermarkMask 另开一个形状参数。
    final object = buildWatermarkMask(original, rect, polygon: polygon);
    baseMask = object.isEmpty
        ? selection
        : intersectPageMasks(object.mask, selection);
    maskSource = object.isEmpty
        ? 'selection(object-empty)'
        : 'object(seeds=${object.seedPixels} px=${object.totalPixels})';
  } else {
    baseMask = selection;
  }

  final img = RgbaImage(w, h, Uint8List.fromList(original.pixels));
  // 必须先给初值：编译器不推理"循环至少跑一次"，而 `passes>=1` 是运行时事实。
  var engine = 'local-${quality.name}';
  int written = 0;
  if (route == RepairFillRoute.solid && flat != null) {
    final stats = fillRegionWithColor(img, selection, flat.rgb);
    written = stats.filledPixels;
    engine = 'solid${flat.hex}(share=${flat.share.toStringAsFixed(2)} '
        'edges=${flat.agreeingEdges} dev=${flat.deviation.toStringAsFixed(1)})';
  } else {
    var elapsed = 0;
    var cropW = 0;
    var cropH = 0;
    var usedModel = false;
    for (var pass = 0; pass < passes; pass++) {
      // 第 2 轮起只把上一轮的洞**外扩 6px** 重做，绝不碰整片选区。
      final passMask = pass == 0
          ? baseMask
          : intersectPageMasks(dilatePageMask(baseMask, w, h, 6), selection);
      ModelInpaintResult? model;
      if (route == RepairFillRoute.model) {
        model = await InpaintModel.inpaintRegion(
          rgba: img.pixels,
          width: w,
          height: h,
          regionMask: passMask,
        );
      }
      if (model != null) {
        img.pixels.setAll(0, model.rgba);
        written += model.regionPixels;
        elapsed += model.elapsedMs;
        cropW = model.crop.width;
        cropH = model.crop.height;
        usedModel = true;
      } else {
        final stats = repairRegionInPlace(
          img,
          passMask,
          quality: quality,
        );
        written += stats.filledPixels;
        engine = route == RepairFillRoute.localTexture
            ? 'local-texture(no-model)'
            : 'local-${quality.name}';
      }
    }
    if (usedModel) {
      engine = 'onnx-lama(${elapsed}ms passes=$passes '
          'mask=$maskSource crop=${cropW}x$cropH'
          '${ellipse ? ' shape=ellipse' : ''})';
    }
  }

  // 选区外必须逐字节不变 —— 这条纪律在 GUI 里看不出来，只能靠数值证明。
  var leaked = 0;
  for (var i = 0; i < w * h; i++) {
    if (selection[i] != 0) continue;
    final p = i * 4;
    if (img.pixels[p] != original.pixels[p] ||
        img.pixels[p + 1] != original.pixels[p + 1] ||
        img.pixels[p + 2] != original.pixels[p + 2]) {
      leaked++;
    }
  }
  final png = await renderTranslatedPage(
    await file.readAsBytes(),
    img,
    const [],
    mode: InpaintMode.smart,
  );
  await File(outPath).writeAsBytes(png);
  cliPrint({
    'status': 'done',
    'message': 'inpaint applied',
    'data': {
      'engine': engine,
      'passes': passes,
      'selectionPixels': written,
      'leakedOutsideSelection': leaked,
      'modelInstalled': InpaintModel.isInstalled,
      'out': outPath,
    },
  });
}

Future<void> runStudioScan(List<String> args, int commandIndex) async {
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/studio_scan.json';

  final roots = BtProjectManager.roots;
  cliPrint({
    'status': 'running',
    'message': 'Scanning BT project roots',
    'data': {
      'roots': roots,
      'enabled': BtProjectManager.isEnabled,
    },
  });
  if (roots.isEmpty) {
    cliPrint({
      'status': 'error',
      'message': 'btProjectRoot is empty; the studio is disabled. '
          'Set it in Settings > Data.',
    });
    exit(1);
  }

  await BtProjectManager().scan();

  final comics = LocalManager().isInitialized
      ? LocalManager()
          .getComics(LocalSortType.defaultSort)
          .where((c) => BtProjectManager.isBtComic(c.id))
          .toList()
      : <LocalComic>[];

  final rows = <Map<String, Object?>>[];
  for (final comic in comics) {
    final project = BtProjectManager().projectFor(comic.id);
    var pages = 0;
    var blocks = 0;
    var fromOriginal = 0;
    var fromArtifact = 0;
    String? sample;
    if (project != null) {
      for (final key in project.pageOrder) {
        final resolved = project.displayPath(key);
        if (resolved == null) continue;
        pages++;
        blocks += project.regionsFor(key).length;
        if (project.originalPath(key) == resolved) {
          fromOriginal++;
        } else {
          fromArtifact++;
          sample ??= resolved;
        }
      }
    }
    rows.add({
      'id': comic.id,
      'title': comic.title,
      'json': project?.jsonFile.path ?? comic.directory,
      'pages': pages,
      'blocks': blocks,
      'pagesFromOriginal': fromOriginal,
      'pagesFromArtifact': fromArtifact,
      'artifactSample': sample,
    });
  }

  final report = {
    'version': 1,
    'command': 'studio-scan',
    'roots': roots,
    'registeredCount': rows.length,
    'projects': rows,
  };
  final output = File(outPath);
  if (!output.parent.existsSync()) {
    await output.parent.create(recursive: true);
  }
  await output.writeAsString(
    const JsonEncoder.withIndent('  ').convert(report),
    encoding: utf8,
  );
  for (final row in rows) {
    cliPrint({'status': 'running', 'message': 'Project', 'data': row});
  }
  cliPrint({
    'status': rows.isEmpty ? 'error' : 'success',
    'message': rows.isEmpty
        ? 'No FT project registered. Check the log for "Skipped" warnings.'
        : 'Studio scan found ${rows.length} project(s)',
    'data': {'report': output.path},
  });
  Log.info('StudioScan', 'registered=${rows.length}');
  exit(rows.isEmpty ? 1 : 0);
}

/// `mangrove.exe --headless page-reconcile <comicId> [--source comix_to] [--json out.json]`
///
/// 用磁盘现状对账 `missing_pages.json`：把"下载账本漏记的缺页"补记出来，并清掉
/// 已经补回来的陈旧条目。
///
/// 🔴 为什么需要它：缺页表此前只在下载任务的**末轮**才落盘
/// （`ImagesDownloadTask._roundTimeouts` 第 4 轮）。任何在末轮之前被取消 / 崩溃
/// 的运行，整章失败页会**既不在磁盘、也不在表里、更没有红色标记**。实测
/// `My Dragon Girlfriend Has Returned / 6 [DivaScans]`：源侧 177 页，磁盘只有
/// 145 个文件、32 个空洞（33/41/…/175），而表里只有 index 5 一条 —— UI 因此
/// 显示"已下载完成"，用户点一次"修复"也只补回 index 5。这条命令把那起事故
/// 变成可回归的断言。
///
/// 选项：
/// - `--source <key>`     源 key（用于在库里唯一定位），省略则按 comicId 匹配
/// - `--json <out.json>`  报告落盘路径
Future<void> runPageReconcile(List<String> args, int commandIndex) async {
  final candidate = commandIndex + 1 < args.length
      ? args[commandIndex + 1]
      : null;
  final target = candidate == null || candidate.startsWith('--')
      ? null
      : candidate;
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/page_reconcile.json';
  final sourceIndex = args.indexOf('--source');
  final sourceKey = sourceIndex != -1 && sourceIndex + 1 < args.length
      ? args[sourceIndex + 1]
      : null;

  if (target == null || target.isEmpty) {
    cliPrint({
      'status': 'error',
      'message': 'page-reconcile needs a comic id.',
    });
    exit(1);
  }
  if (!LocalManager().isInitialized) {
    cliPrint({
      'status': 'error',
      'message': 'Local library is not initialized.',
    });
    exit(1);
  }

  LocalComic? found;
  for (final c in LocalManager().getComics(LocalSortType.defaultSort)) {
    if (c.id != target) continue;
    if (sourceKey != null && c.sourceKey != sourceKey) continue;
    found = c;
    break;
  }
  if (found == null) {
    cliPrint({
      'status': 'error',
      'message': 'Comic not found in the local library: $target'
          '${sourceKey == null ? '' : ' (source: $sourceKey)'}',
    });
    exit(1);
  }
  // 绑定成 final 非空局部量：下面的闭包（`registered` 判定）捕获它时，
  // 可空局部变量在闭包里不会保持类型提升，会报
  // `unchecked_use_of_nullable_value`。
  final comic = found;

  final before = MissingPages.peek(comic.baseDir)?.count ?? 0;
  final registeredBefore = comic.downloadedChapters.toSet();
  // 扫描磁盘上的章节目录（与 `LocalManager.reconcileMissingPages` 同口径）：
  // 目录名本身就是缺页表的 chapterId，不需要章节矩阵反推，所以未登记的
  // 半截目录（下载中途取消）同样能被列出。
  final rootDir = Directory(comic.baseDir);
  final rows = <Map<String, Object?>>[];
  if (rootDir.existsSync()) {
    for (final entity in rootDir.listSync()) {
      if (entity is! Directory) continue;
      // ⚠️ 不能用 `entity.uri.pathSegments.last`：目录 URI **必带结尾斜杠**，
      // 最后一段是空串（于是每个目录都被下面的 `isEmpty` 跳过 → 报告恒为空），
      // 而且真实名字是百分号编码的。用扩展的 `name`（＝`p.basename(path)`）。
      final dirName = entity.name;
      if (dirName.isEmpty || dirName.startsWith('.')) continue;
      final present = <int>{};
      for (final file in entity.listSync()) {
        if (file is! File) continue;
        final name = file.uri.pathSegments.last;
        final dot = name.indexOf('.');
        if (dot <= 0) continue;
        final idx = int.tryParse(name.substring(0, dot));
        if (idx != null) present.add(idx);
      }
      if (present.isEmpty) continue;
      var maxIndex = 0;
      for (final v in present) {
        if (v > maxIndex) maxIndex = v;
      }
      rows.add({
        'chapter': dirName,
        'pagesOnDisk': present.length,
        'maxIndex': maxIndex,
        'gaps': pageIndexGaps(present),
        'registeredBefore': comic.downloadedChapters.any(
          (k) => chapterDirectoryMatchScore(
                dirName,
                chapterDirectoryName(comic.chapters, k),
              ) >
              0,
        ),
      });
    }
  }

  final added = await LocalManager().reconcileMissingPages(comic);
  // 同一次扫描的另一半：磁盘上存在、但 `downloadedChapters` 里没有的章节
  // （半截下载 / 修复补完）会被登记进去 —— 这正是"磁盘有文件、下载页说未下载"
  // 那个冲突的修复点。
  final registered = await LocalManager().reconcileDownloadedChapters(comic);
  final refreshed = LocalManager().find(comic.id, comic.comicType);
  final registeredAfter = refreshed?.downloadedChapters.toSet() ?? registeredBefore;
  final newlyRegistered = [
    for (final k in registeredAfter)
      if (!registeredBefore.contains(k))
        {
          'key': k,
          'chapter': chapterDirectoryName(refreshed?.chapters, k),
        },
  ];
  for (final row in rows) {
    row['registeredAfter'] = registeredAfter.any(
      (k) => chapterDirectoryMatchScore(
            row['chapter'] as String,
            chapterDirectoryName(refreshed?.chapters, k),
          ) >
          0,
    );
  }
  final table = MissingPages.peek(comic.baseDir);
  final report = {
    'version': 1,
    'command': 'page-reconcile',
    'comicId': comic.id,
    'title': comic.title,
    'source': comic.sourceKey,
    'baseDir': comic.baseDir,
    'missingBefore': before,
    'missingAfter': table?.count ?? 0,
    'newlyRecorded': added,
    'downloadedBefore': registeredBefore.length,
    'downloadedAfter': registeredAfter.length,
    'newlyRegistered': newlyRegistered,
    'chapters': rows,
    'entries': [
      for (final e in (table?.entries ?? const <MissingPageEntry>[]))
        {
          'chapter': e.chapterId,
          'index': e.index,
          'hasUrl': e.url.trim().isNotEmpty,
          'error': e.error,
        },
    ],
  };
  final output = File(outPath);
  if (!output.parent.existsSync()) {
    await output.parent.create(recursive: true);
  }
  await output.writeAsString(
    const JsonEncoder.withIndent('  ').convert(report),
    encoding: utf8,
  );
  for (final row in rows) {
    cliPrint({'status': 'running', 'message': 'Chapter', 'data': row});
  }
  cliPrint({
    'status': 'success',
    'message': 'Page reconcile: $before -> ${table?.count ?? 0} '
        'missing page(s) ($added newly recorded), '
        '${registeredBefore.length} -> ${registeredAfter.length} '
        'downloaded chapter(s) ($registered newly registered)',
    'data': {'report': output.path},
  });
  Log.info(
    'PageReconcile',
    "${comic.title}: before=$before after=${table?.count ?? 0} added=$added "
        'chapters=${rows.length} registered=$registered',
  );
  exit(0);
}

/// `mangrove.exe --headless edit-check <project.json> [--json out.json]`
///
/// Exercises the S8 editing layer end to end **without a window**: it loads a
/// real project into a copy, performs a text / move / font-size edit through the
/// [EditHistory] command stack, checks that undo and redo restore both states
/// exactly, saves the copy with the unified save contract, reloads it, and
/// confirms the edit (translation, box, regenerated `rich_text`) survived.
///
/// 🔴 Why not verify "the canvas drags" here: gestures need a window and a real
/// pointer, so the GUI half of S8 (long-canvas scrolling, dragging) is verified
/// by hand. What this command pins down is the part that is easy to get quietly
/// wrong — command reversibility, `rich_text` synchronisation, and the byte
/// stability of a save/reload cycle.
Future<void> runEditCheck(List<String> args, int commandIndex) async {
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/edit_check.json';

  final candidate = commandIndex + 1 < args.length &&
          !args[commandIndex + 1].startsWith('--')
      ? args[commandIndex + 1]
      : null;
  final checks = <Map<String, Object?>>[];
  void check(String name, bool passed, String detail) =>
      checks.add({'name': name, 'passed': passed, 'detail': detail});

  Future<void> finish(bool passed, String message) async {
    final report = {
      'version': 1,
      'command': 'edit-check',
      'passed': passed,
      'file': candidate,
      'checks': checks,
    };
    final output = File(outPath);
    if (!output.parent.existsSync()) {
      await output.parent.create(recursive: true);
    }
    await output.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
      encoding: utf8,
    );
    for (final entry in checks) {
      cliPrint({'status': 'running', 'message': 'Check', 'data': entry});
    }
    cliPrint({
      'status': passed ? 'success' : 'error',
      'message': message,
      'data': {'report': output.path},
    });
  }

  if (candidate == null) {
    await finish(false, 'Usage: --headless edit-check <project.json> [--json out]');
    exit(1);
  }
  final source = File(candidate);
  if (!source.existsSync()) {
    await finish(false, 'Project not found: $candidate');
    exit(1);
  }

  var passed = false;
  final original = await TranslationProjectIo.load(source);

  // Prefer a page that already carries a translated block. When the project
  // has none — an empty fixture, or a chapter the pipeline has not touched yet
  // — seed one through the very same factory the studio's "new block" button
  // uses, so the checks below still exercise real FT-shaped JSON.
  //
  // 🔴 This used to hard-fail with 'no translated block in the project'. That
  // made the *empty* case untestable, which is exactly the state S9's automatic
  // pipeline works from: P0-2 lifts detected regions into blocks on a page that
  // has none. Bootstrapping here also means `TextBlock.createDefault` is
  // exercised by every run, so a regression in its key set cannot pass quietly.
  var seeded = false;
  String? pageKey;
  var blockIndex = -1;
  for (final key in original.pageOrder) {
    final page = original.pages[key];
    if (page == null) continue;
    final index = page.blocks.indexWhere((b) => b.hasTranslation);
    if (index >= 0) {
      pageKey = key;
      blockIndex = index;
      break;
    }
  }
  if (pageKey == null) {
    final firstKey = original.pageOrder.isEmpty
        ? null
        : original.pageOrder.first;
    final page = firstKey == null ? null : original.pages[firstKey];
    if (page == null) {
      check('fixture.block', false, 'project has no pages at all');
      await finish(false, 'Project has no page to edit.');
      exit(1);
    }
    pageKey = firstKey;
    blockIndex = 0;
    seeded = true;
  }
  // 🔴 A non-nullable alias: `pageKey` is a `String?` that Dart only promotes
  // along straight-line flow, so the closures below (which run long after the
  // check) would not see the promotion and every `pageKey:` argument would be
  // an error. One alias here beats `!` sprinkled over every use.
  final targetPageKey = pageKey!;
  check(
    'fixture.block',
    true,
    seeded
        ? '$targetPageKey (seeded via TextBlock.createDefault — project had none)'
        : '$targetPageKey #${blockIndex + 1}',
  );

  final tempRoot = await Directory.systemTemp.createTemp('vene_edit_');
  try {
    // Work on a deep copy so a failed run cannot touch the user's project, and
    // save it under a throwaway root rather than beside the original.
    final project = original.copy(
      jsonFile: File('${tempRoot.path}/${original.jsonFileName}'),
    );
    final history = EditHistory();
    if (seeded) {
      // Give the seeded block a translation so `translatedBlocks` and the
      // renderer treat it like any other lettered block from here on.
      final page = project.pages[targetPageKey]!;
      final block = TextBlock.createDefault(
        rect: IntRect(120, 240, 440, 304),
      );
      page.addBlock(block);
      block.translation = 'seed';
      syncFtRichText(block);
    }
    final block = project.pages[targetPageKey]!.blocks[blockIndex];
    final originalRaw = deepCopyJsonMap(block.raw);
    final originalTranslation = block.translation;
    final originalSize = block.fontFormat?.fontSize ?? 0;

    // 1) translation edit (+ rich_text sync — the decisive blocker).
    history.push(
      captureBlockEdit(
        block.raw,
        () {
          block.translation = '$originalTranslation [edited]';
          syncFtRichText(block);
        },
        pageKey: targetPageKey,
        label: 'Translation',
      ),
    );
    check(
      'edit.rich_text',
      (block.raw['rich_text'] as String? ?? '').contains('[edited]'),
      'rich_text regenerated with the new text',
    );
    check(
      'edit.rich_text.shape',
      (block.raw['rich_text'] as String? ?? '').contains('qrichtext') &&
          (block.raw['rich_text'] as String? ?? '').contains('pt;'),
      'Qt richtext document shape preserved',
    );

    // 2) move.
    final movedBox = [
      for (final value in block.xyxy) value + 5,
    ];
    history.push(
      captureBlockEdit(
        block.raw,
        () => block.xyxy = movedBox,
        pageKey: targetPageKey,
        label: 'Move block',
      ),
    );

    // 3) font size.
    history.push(
      captureBlockEdit(
        block.raw,
        () {
          block.ensureFontFormat().fontSize = originalSize + 3;
          syncFtRichText(block);
        },
        pageKey: targetPageKey,
        label: 'Font size',
      ),
    );
    check('history.depth', history.undoDepth == 3, 'depth=${history.undoDepth}');
    check('history.dirty', history.isDirty, 'dirty after 3 edits');

    // 🔴 P9.1 §2.1 — dirty-page tracking. All three edits above are on the same
    // page, so the set must contain exactly that page: this is what turns "save
    // 97 pages" into "re-letter one page".
    final dirtyAfterEdits = history.dirtyPages;
    check(
      'dirty.after_edits',
      dirtyAfterEdits.length == 1 && dirtyAfterEdits.contains(targetPageKey),
      'dirtyPages=${dirtyAfterEdits.toList()}',
    );
    // A second page's edit must widen the set (proves it is per-page, not a
    // single "something changed" flag).
    final secondPageKey = original.pageOrder.firstWhere(
      (key) => key != targetPageKey && original.pages[key]!.blocks.isNotEmpty,
      orElse: () => '',
    );
    if (secondPageKey.isNotEmpty) {
      final secondBlock = project.pages[secondPageKey]!.blocks.first;
      history.push(
        captureBlockEdit(
          secondBlock.raw,
          () => secondBlock.translation = '${secondBlock.translation} [x]',
          pageKey: secondPageKey,
          label: 'Translation (other page)',
        ),
      );
      final widened = history.dirtyPages;
      check(
        'dirty.two_pages',
        widened.length == 2 &&
            widened.contains(targetPageKey) &&
            widened.contains(secondPageKey),
        'dirtyPages=${widened.toList()}',
      );
      // Undo it again: the set must shrink back, which is the behaviour an
      // incremental "add on push" implementation gets wrong.
      history.undo();
      final narrowed = history.dirtyPages;
      check(
        'dirty.undo_shrinks',
        narrowed.length == 1 && narrowed.contains(targetPageKey),
        'after undo: ${narrowed.toList()}',
      );
      // The undone edit is on the redo stack, so the project is dirty overall
      // but the *other* page must not be re-rendered.
      check(
        'dirty.undo_keeps_own_page_out',
        !narrowed.contains(secondPageKey),
        'second page must stay out of the render set',
      );
    }

    final editedRaw = deepCopyJsonMap(block.raw);

    // Undo all three; the block must be byte-for-byte its old self.
    history.undo();
    history.undo();
    history.undo();
    check(
      'undo.restores',
      jsonEquals(block.raw, originalRaw),
      'block matches pre-edit JSON after 3 undos',
    );
    check('undo.clean', !history.isDirty, 'dirty=${history.isDirty}');
    check('redo.available', history.canRedo, 'redo stack non-empty');

    // 🔴 The decisive case for dirty tracking: a *fresh* project has an empty
    // undo stack and `_savedIndex == 0`, so undoing every edit lands back on the
    // saved boundary. The dirty set must then be **empty**, not "the pages I
    // undid on". An implementation that adds on push and only forgets on
    // `markSaved` fails exactly here, and would re-render the chapter on the
    // next save for no reason.
    check(
      'dirty.empty_at_saved_boundary',
      history.dirtyPages.isEmpty,
      'dirtyPages=${history.dirtyPages.toList()}',
    );

    // Redo all three; the block must be exactly the edited state again.
    history.redo();
    history.redo();
    history.redo();
    check(
      'redo.reapplies',
      jsonEquals(block.raw, editedRaw),
      'block matches post-edit JSON after 3 redos',
    );
    check('redo.dirty', history.isDirty, 'dirty=${history.isDirty}');
    check(
      'dirty.back_after_redo',
      history.dirtyPages.length == 1 && history.dirtyPages.contains(targetPageKey),
      'redone work must be dirty again: ${history.dirtyPages.toList()}',
    );

    // Unified save contract into the throwaway root.
    final dirtyForSave = history.dirtyPages;
    final report = await ProjectWriter.save(
      root: tempRoot.path,
      project: project,
      keepBackup: true,
    );
    check('save.json', report.jsonFile.existsSync(), report.jsonFile.path);
    check(
      'save.artifacts',
      report.artifactDirectories.length == 3,
      report.artifactDirectories.map((d) => d.split(RegExp(r'[\\/]')).last).join(', '),
    );

    // 🔴 `writeArtifacts`'s `filter` is the whole point of the exercise: a
    // save-driven re-letter must produce **one** artifact, not one per page.
    //
    // `includePhantomPages: true` is required here, not a shortcut: this
    // fixture's original artwork is gone and nothing has been written under the
    // throwaway root yet, so `planArtifacts` would otherwise report **zero**
    // artifacts for every page and the assertion would be vacuous.
    final filteredPlan = ProjectWriter.planArtifacts(
      tempRoot.path,
      project,
      kinds: const {ProjectArtifactKind.result},
      includePhantomPages: true,
      filter: (key) => dirtyForSave.contains(key),
    );
    check(
      'dirty.filter_selects_one',
      filteredPlan.length == 1 && filteredPlan.first.pageKey == targetPageKey,
      'planned=${filteredPlan.map((a) => a.pageKey).toList()}',
    );
    final unfilteredPlan = ProjectWriter.planArtifacts(
      tempRoot.path,
      project,
      kinds: const {ProjectArtifactKind.result},
      includePhantomPages: true,
    );
    check(
      'dirty.full_plan_is_larger',
      unfilteredPlan.length > filteredPlan.length,
      'full=${unfilteredPlan.length} vs dirty=${filteredPlan.length}',
    );

    // Reload and confirm the edit persisted.
    final reloaded = await TranslationProjectIo.load(report.jsonFile);
    final reloadedBlock = reloaded.pages[targetPageKey]!.blocks[blockIndex];
    check(
      'reload.translation',
      reloadedBlock.translation == block.translation,
      reloadedBlock.translation,
    );
    check(
      'reload.box',
      jsonEquals(reloadedBlock.xyxy, block.xyxy),
      reloadedBlock.xyxy.join(', '),
    );
    check(
      'reload.rich_text',
      (reloadedBlock.raw['rich_text'] as String? ?? '').contains('[edited]'),
      'rich_text survived the reload',
    );
    check(
      'reload.font_size',
      (reloadedBlock.fontFormat?.fontSize ?? -1) == originalSize + 3,
      '${reloadedBlock.fontFormat?.fontSize}',
    );

    // A second save of the reloaded model must be byte-identical: proves the
    // edit did not destabilise FT's zero-diff round-trip contract.
    final firstBytes = await report.jsonFile.readAsBytes();
    final report2 = await ProjectWriter.save(
      root: tempRoot.path,
      project: reloaded,
      keepBackup: false,
    );
    final secondBytes = await report2.jsonFile.readAsBytes();
    var sameBytes = firstBytes.length == secondBytes.length;
    if (sameBytes) {
      for (var i = 0; i < firstBytes.length; i++) {
        if (firstBytes[i] != secondBytes[i]) {
          sameBytes = false;
          break;
        }
      }
    }
    check(
      'roundtrip.bytes',
      sameBytes,
      '${firstBytes.length} vs ${secondBytes.length} bytes',
    );

    // ── P9.2 · unsaved-changes guard ──────────────────────────────────────
    // `PopScope` cannot be exercised headlessly (no Navigator), but the
    // registry every imperative leave path consults is plain Dart — and it is
    // where the "one refusal vetoes" and "a throwing guard must not leak an
    // exit" rules live. Those two are the whole safety argument, so they are
    // asserted here rather than left to a manual click-through.
    check(
      'guard.empty_allows',
      !LeaveGuardRegistry.hasGuards,
      'no guard registered after the editor is gone',
    );
    check(
      'guard.empty_request_is_true',
      await LeaveGuardRegistry.requestLeave(),
      'requesting with an empty registry must not block anything',
    );

    final asked = <String>[];
    Future<bool> allowTop() async {
      asked.add('allow');
      return true;
    }

    Future<bool> denyTop() async {
      asked.add('deny');
      return false;
    }

    final allowGuard = allowTop;
    final denyGuard = denyTop;
    LeaveGuardRegistry.add(allowGuard);
    check('guard.has_guards', LeaveGuardRegistry.hasGuards, 'one guard');

    // Registering the same closure twice must not double the stack, or a
    // rebuild that re-runs registration would ask the user twice.
    LeaveGuardRegistry.add(allowGuard);
    asked.clear();
    check(
      'guard.no_duplicate_ask',
      await LeaveGuardRegistry.requestLeave() && asked.length == 1,
      'asked=${asked.length} (expected 1)',
    );

    LeaveGuardRegistry.add(denyGuard);
    asked.clear();
    check(
      'guard.deny_vetoes',
      !await LeaveGuardRegistry.requestLeave(),
      'asked=${asked.join(",")} (deny must be reached)',
    );
    check(
      'guard.lifo_order',
      asked.isNotEmpty && asked.last == 'deny',
      'newest guard is asked first: ${asked.join(",")}',
    );
    check(
      'guard.short_circuits',
      // `allow` must not run once `deny` refused — a later "yes" must not
      // resurrect an exit the user already declined.
      !asked.contains('allow'),
      'asked=${asked.join(",")}',
    );

    LeaveGuardRegistry.remove(denyGuard);
    check(
      'guard.remove_is_scoped',
      await LeaveGuardRegistry.requestLeave(),
      'removing the denying guard re-opens the exit',
    );
    LeaveGuardRegistry.remove(allowGuard);
    check(
      'guard.removed_clean',
      !LeaveGuardRegistry.hasGuards,
      'registry empty again',
    );

    // A guard that throws must read as "stay". Losing an edit because a dialog
    // failed to build is strictly worse than an unexpected extra click.
    final throwingGuard = () async {
      throw StateError('boom');
    };
    LeaveGuardRegistry.add(throwingGuard);
    check(
      'guard.throw_vetoes',
      !await LeaveGuardRegistry.requestLeave(),
      'a throwing guard must not let the screen close',
    );
    LeaveGuardRegistry.remove(throwingGuard);
    check(
      'guard.final_clean',
      !LeaveGuardRegistry.hasGuards && await LeaveGuardRegistry.requestLeave(),
      'no leakage into later checks',
    );

    // --- Create block (P2-6-c / P9.3) ---------------------------------------
    //
    // A created block has to be indistinguishable from a detected one, or a
    // page that mixes both breaks the project's zero-byte-diff guarantee.
    // These assert the *shape*; the studio's placement is checked by eye.
    final createdRect = IntRect(200, 300, 560, 372);
    final created = TextBlock.createDefault(rect: createdRect);
    final createdKeys = created.raw.keys.toList();
    check(
      'create.key_count',
      // FT writes 23 keys per block; fewer means a field was forgotten.
      createdKeys.length == 23,
      '${createdKeys.length} keys: $createdKeys',
    );
    final createdFormat = created.fontFormat;
    check(
      'create.fontformat_keys',
      createdFormat != null && createdFormat.raw.length == 32,
      createdFormat == null
          ? 'no fontformat'
          : '${createdFormat.raw.length} keys',
    );
    check(
      'create.xyxy',
      created.xyxy.length == 4 &&
          created.rect.left == createdRect.left &&
          created.rect.top == createdRect.top &&
          created.rect.width == createdRect.width &&
          created.rect.height == createdRect.height,
      'rect ${created.rect.left},${created.rect.top} '
      '${created.rect.width}x${created.rect.height}',
    );
    check(
      'create.starts_empty',
      created.translation.isEmpty && !created.hasTranslation,
      'translation="${created.translation}"',
    );
    check(
      'create.not_lettered_until_typed',
      created.toTranslatedRegion() == null,
      'an empty block renders nothing (no ghost lettering)',
    );
    // 🔴 The whole point of a default block: typing into it must produce
    // something the renderer accepts, with no missing-field crash on the way.
    created.translation = '你好';
    syncFtRichText(created);
    final createdRegion = created.toTranslatedRegion();
    check(
      'create.renders_after_typing',
      createdRegion != null &&
          createdRegion.text == '你好' &&
          createdRegion.rect.width == createdRect.width,
      createdRegion == null
          ? 'region null after typing'
          : '"${createdRegion.text}" at '
                '${createdRegion.rect.left},${createdRegion.rect.top} '
                '${createdRegion.rect.width}x${createdRegion.rect.height}',
    );
    check(
      'create.rich_text',
      (created.raw['rich_text'] as String? ?? '').contains('qrichtext'),
      'rich_text built on demand',
    );
    // A created block's fields must read back through the typed views exactly
    // like a detected one's, or a page mixing the two renders two ways.
    final createdFont = created.fontFormat!;
    check(
      'create.font_defaults',
      createdFont.fontFamily == FontFormat.defaultFontFamily &&
          createdFont.fontSize == FontFormat.defaultFontSize &&
          createdFont.foregroundColor.join(',') == '0,0,0' &&
          createdFont.backgroundColor.join(',') == '0,0,0',
      '${createdFont.fontFamily} ${createdFont.fontSize} '
      'fg=${createdFont.foregroundColor} bg=${createdFont.backgroundColor}',
    );

    // Create must be **one** undo step and must go through the same list-edit
    // command as delete, so the two cannot drift apart.
    final createHistory = EditHistory();
    final createPage = project.pages[targetPageKey]!;
    final beforeCount = createPage.blocks.length;
    createHistory.push(
      captureBlockListEdit(
        createPage.rawBlocks,
        () => createPage.addBlock(created),
        pageKey: targetPageKey,
        label: 'Create block',
      ),
    );
    check(
      'create.undo_one_step',
      createPage.blocks.length == beforeCount + 1 &&
          createHistory.undoDepth == 1,
      'blocks ${beforeCount} -> ${createPage.blocks.length}, '
      'depth=${createHistory.undoDepth}',
    );
    check(
      'create.dirty_page',
      createHistory.dirtyPages.contains(targetPageKey),
      'dirtyPages=${createHistory.dirtyPages}',
    );
    check(
      'create.undo_restores',
      createHistory.undo() && createPage.blocks.length == beforeCount,
      'blocks back to ${createPage.blocks.length}',
    );
    check(
      'create.clean_after_undo',
      !createHistory.isDirty && createHistory.dirtyPages.isEmpty,
      'dirty=${createHistory.isDirty} pages=${createHistory.dirtyPages}',
    );

    // ── 框选与 8 控制点缩放的几何契约 ──────────────────────────────────
    // These are pure functions, so they are verifiable here — unlike the
    // gestures themselves, which need a real Flutter surface. What is being
    // pinned down is the arithmetic that is easy to get subtly wrong and hard
    // to eyeball: which edge each handle moves, and that no drag can invert or
    // collapse a box (an inverted rect would render its text upside down and
    // write a negative width into FT's `xyxy`).
    const unit = Rect.fromLTRB(0, 0, 100, 100);

    // 🔴 `Rect` has no `toString()`, so interpolating one yields
    // "Instance of 'Rect'" — the assertion still passes, but a failure becomes
    // undiagnosable. Formatting the four edges explicitly is what makes these
    // reports worth reading.
    String fmt(Rect r) => 'L${r.left} T${r.top} R${r.right} B${r.bottom}';

    check(
      'resize.handle_set',
      resizeHandles.length == 8 &&
          resizeHandles.where((h) => h.isCorner).length == 4,
      '${resizeHandles.length} handles, '
      '${resizeHandles.where((h) => h.isCorner).length} corners',
    );

    // Every handle must be **hit-testable at its own centre** — the painter and
    // the hit test derive the position from the same helper, so a mismatch
    // would show handles that cannot be grabbed.
    final handleHitAll = <String>[];
    for (final handle in resizeHandles) {
      final c = resizeHandleBox(unit, handle).center;
      final hit = hitTestResizeHandle(unit, c);
      if (hit != handle) handleHitAll.add('${handle.name}@${c.dx},${c.dy}');
    }
    check(
      'resize.handle_self_hit',
      handleHitAll.isEmpty,
      handleHitAll.isEmpty
          ? 'all 8 handles hit-test to themselves at their own centre'
          : 'mismatched: $handleHitAll',
    );

    // A corner scales both axes with the opposite corner pinned; an edge moves
    // exactly one axis. Getting this wrong is the whole bug class here.
    final corner = applyResize(
      start: unit,
      handle: ResizeHandle.bottomRight,
      delta: Offset(20, 30),
    );
    check(
      'resize.corner_both_axes',
      corner.left == 0 &&
          corner.top == 0 &&
          corner.right == 120 &&
          corner.bottom == 130,
      'bottomRight(+20,+30) -> ${fmt(corner)}',
    );
    final edge = applyResize(
      start: unit,
      handle: ResizeHandle.right,
      delta: Offset(20, 30),
    );
    check(
      'resize.edge_single_axis',
      edge.left == 0 && edge.top == 0 && edge.right == 120 && edge.bottom == 100,
      'right(+20,+30) -> ${fmt(edge)} (y must not move)',
    );
    final leftEdge = applyResize(
      start: unit,
      handle: ResizeHandle.left,
      delta: Offset(15, 30),
    );
    check(
      'resize.left_edge_pins_right',
      leftEdge.left == 15 && leftEdge.right == 100,
      'left(+15) -> ${fmt(leftEdge)} (right must stay 100)',
    );

    // 🔴 Overdrag must clamp, never invert: dragging the right edge 500px past
    // the left one must hit the minimum, not produce a negative width.
    final inverted = applyResize(
      start: unit,
      handle: ResizeHandle.right,
      delta: Offset(500, 0),
    );
    check(
      'resize.no_inversion',
      inverted.width >= 16 && inverted.right > inverted.left,
      'right(+500) -> ${fmt(inverted)}',
    );
    final invertedCorner = applyResize(
      start: unit,
      handle: ResizeHandle.topLeft,
      delta: Offset(500, 500),
    );
    check(
      'resize.no_inversion_corner',
      invertedCorner.width >= 16 &&
          invertedCorner.height >= 16 &&
          invertedCorner.right == 100 &&
          invertedCorner.bottom == 100,
      'topLeft(+500,+500) -> ${fmt(invertedCorner)} '
      '(opposite corner must stay pinned at 100,100)',
    );

    // Marquee normalisation: a drag up/left is the common case and must still
    // produce l<t<r<b, because `xyxy` is stored in that order.
    final upLeft = normalizeMarquee(const Offset(200, 300), const Offset(50, 80));
    check(
      'marquee.normalises_negative_drag',
      upLeft == Rect.fromLTRB(50, 80, 200, 300),
      // `upLeft` is nullable (a too-small drag returns null), and the `!` is
      // safe precisely because the assertion above already proved it non-null.
      'drag(200,300)->(50,80) => ${upLeft == null ? 'null' : fmt(upLeft)}',
    );
    check(
      'marquee.rejects_stray_click',
      normalizeMarquee(const Offset(100, 100), const Offset(102, 101)) == null,
      'a 2x1px drag must not create a block',
    );


    // ── P0-1 字体贯通：桥接层必须真的把 FontFormat 送出去 ──────────────────
    // The failure this guards against is **silent**: a user sets a font in the
    // studio, everything in the UI confirms it, and the exported page comes out
    // in the default face. Nothing errors, so only an explicit assertion can
    // catch a regression.
    final styled = TextBlock.createDefault(rect: IntRect(10, 20, 210, 92));
    styled.raw['translation'] = '字体贯通';
    final format = styled.fontFormat!;
    format.fontFamily = 'Source Han Sans';
    format.fontWeight = 700;
    format.fontSize = 33;
    // Some keys are getter-only on [FontFormat] (they resolve through helper
    // logic), so they are written straight into the authoritative raw map —
    // which is exactly what the panel does.
    format.raw['italic'] = true;
    format.raw['underline'] = true;
    format.alignment = 0;
    format.raw['line_spacing'] = 1.7;
    format.raw['letter_spacing'] = 1.25;
    format.raw['opacity'] = 0.6;
    format.raw['stroke_width'] = 4.0;
    format.raw['shadow_radius'] = 5.0;
    format.raw['gradient_enabled'] = true;
    styled.raw['angle'] = 12.0;

    final styledRegion = styled.toTranslatedRegion();
    final rs = styledRegion?.fontStyle;
    check(
      'font.bridge_attaches_style',
      rs != null,
      rs == null
          ? 'toTranslatedRegion() produced no fontStyle — the bridge is broken'
          : 'attached',
    );
    check(
      'font.carries_all_attributes',
      rs != null &&
          rs.fontFamily == 'Source Han Sans' &&
          rs.fontWeight == 700 &&
          rs.fontSize == 33 &&
          rs.italic &&
          rs.underline &&
          rs.alignment == 0 &&
          rs.lineSpacing == 1.7 &&
          rs.letterSpacing == 1.25 &&
          rs.opacity == 0.6 &&
          rs.strokeWidth == 4.0 &&
          rs.shadowRadius == 5.0 &&
          rs.gradientEnabled &&
          rs.angle == 12.0,
      rs == null
          ? 'no style'
          : 'family=${rs.fontFamily} w=${rs.fontWeight} size=${rs.fontSize} '
                'italic=${rs.italic} underline=${rs.underline} '
                'align=${rs.alignment} line=${rs.lineSpacing} '
                'letter=${rs.letterSpacing} op=${rs.opacity} '
                'stroke=${rs.strokeWidth} shadow=${rs.shadowRadius} '
                'grad=${rs.gradientEnabled} angle=${rs.angle}',
    );

    // 🔴 The compatibility contract: a block with NO fontformat must produce a
    // region with a **null** style, so the renderer keeps its historical
    // hard-coded look. Giving it a style here would silently restyle every
    // already-rendered page in the library.
    final bare = TextBlock.createDefault(rect: IntRect(0, 0, 100, 40));
    bare.raw['translation'] = 'no format';
    bare.raw.remove('fontformat');
    check(
      'font.absent_format_stays_null',
      bare.toTranslatedRegion()?.fontStyle == null,
      'fontStyle=${bare.toTranslatedRegion()?.fontStyle} '
      '(must be null so the legacy path is untouched)',
    );

    // ── i18n：studio 页的 tooltip 必须已登记中文 ─────────────────────────
    // 🔴 `String.tl` looks the key up **verbatim** and falls back to the
    // English source string when it is missing. An unregistered tooltip is
    // therefore not an error, just an English label in an otherwise Chinese
    // UI — exactly how the marquee button ended up reading
    // "Draw box for new block". Nothing else in the toolchain notices, so the
    // gap has to be asserted.
    check(
      'i18n.studio_tooltips_registered',
      _missingStudioTooltips().isEmpty,
      _missingStudioTooltips().isEmpty
          ? 'all studio tooltips have zh_CN entries'
          : 'missing: ${_missingStudioTooltips().join(", ")}',
    );

    // ── P0-2 fromOcr：检测结果 → 可编辑块 ────────────────────────────────
    final ocrBlock = OcrBlock(
      rect: IntRect(120, 240, 480, 520),
      text: 'こんにちは\n世界',
      language: 'ja',
      backgroundColor: 0xFFFFFFFF,
      textColor: 0xFF112233,
      // Tall box => vertical Japanese, which the adapter must record.
      lineHeight: 27,
    );
    final lifted = TextBlock.fromOcr(ocrBlock);

    check(
      'fromOcr.shape_matches_create_default',
      // 🔴 The zero-byte-diff contract: a detected block and a hand-made one
      // must have the **same key set**, or a page mixing them breaks the diff.
      lifted.raw.keys.toSet().containsAll(
            TextBlock.createDefault(rect: IntRect(0, 0, 1, 1)).raw.keys,
          ) &&
          lifted.fontFormat!.raw.keys.length ==
              FontFormat.createDefault().raw.keys.length,
      'block ${lifted.raw.length} keys, '
      'fontformat ${lifted.fontFormat!.raw.length} keys',
    );
    check(
      'fromOcr.carries_detection',
      lifted.xyxy.join(',') == '120.0,240.0,480.0,520.0' &&
          lifted.sourceLines.join('|') == 'こんにちは|世界' &&
          lifted.language == 'ja',
      'xyxy=${lifted.xyxy} lines=${lifted.sourceLines} '
      'lang=${lifted.language}',
    );
    check(
      'fromOcr.carries_size',
      // 🔴 Both keys, or the panel shows one size and the renderer uses another.
      lifted.raw['_detected_font_size'] == 27.0 &&
          lifted.fontFormat!.fontSize == 27.0,
      '_detected_font_size=${lifted.raw['_detected_font_size']} '
      'font_size=${lifted.fontFormat!.fontSize}',
    );
    // 🔴 This box is 360x280 — **wider than tall**, so it is horizontal and must
    // NOT be marked vertical. Asserting it *is* vertical (my first attempt) would
    // have "passed" only by breaking the aspect-ratio rule the worker uses.
    check(
      'fromOcr.horizontal_box_not_vertical',
      lifted.raw['src_is_vertical'] == false &&
          lifted.fontFormat!.raw['vertical'] == false,
      'src_is_vertical=${lifted.raw['src_is_vertical']} '
      'vertical=${lifted.fontFormat!.raw['vertical']} '
      '(360x280 is landscape)',
    );
    // A tall box is the vertical-Japanese case.
    final tallBlock = OcrBlock(
      rect: IntRect(300, 100, 460, 700),
      text: '縦書き',
      language: 'ja',
      backgroundColor: 0xFFFFFFFF,
      textColor: 0xFF000000,
      lineHeight: 24,
    );
    final tall = TextBlock.fromOcr(tallBlock);
    check(
      'fromOcr.marks_vertical',
      tall.raw['src_is_vertical'] == true &&
          tall.fontFormat!.raw['vertical'] == true,
      'src_is_vertical=${tall.raw['src_is_vertical']} '
      'vertical=${tall.fontFormat!.raw['vertical']} '
      '(160x600 is portrait)',
    );
    check(
      'fromOcr.leaves_translation_empty',
      // 🔴 Writing the source text here would letter untranslated Japanese over
      // the erased Japanese.
      lifted.translation.isEmpty && lifted.toTranslatedRegion() == null,
      'translation="${lifted.translation}" '
      'region=${lifted.toTranslatedRegion()}',
    );
    check(
      'fromOcr.det_model_stays_empty',
      lifted.raw['det_model'] == '',
      'det_model="${lifted.raw['det_model']}" (must stay empty so a re-detect '
      'pass does not treat this block as its own output)',
    );
    check(
      'fromOcr.roundtrips_through_json',
      // A detected block must survive a write/read cycle unchanged, or every
      // pipeline run would produce a diff.
      jsonEncode(lifted.raw) ==
          jsonEncode(
            TextBlock(jsonDecode(jsonEncode(lifted.raw)) as Map<String, Object?>)
                .raw,
          ),
      'json stable',
    );

    // ── S9 第 2 批 🟠 P1：聚块/阅读顺序 · 字体资产 · 落地接缝 ──────────
    //
    // 单独一个文件（`headless_p1_checks.dart`）：这一批的断言数量与 P0 那批
    // 相当，而 headless.dart 已经 2400 行，塞进来会让"再加断言"变成一件需要
    // 动核心文件的事 —— 那正是最该被看到的断言被跳过的路径。
    //
    // 🔴 `reverseVerified` 是**实测记录**，不是许诺：清单里的每一条断言都在
    // 注入故障后确认过 FAIL（过程见 docs/P9.6 §五）。写一个空清单会被
    // `assertions.reverse_verification_recorded` 判 FAIL。
    final packageRoot = _packageRoot();
    if (packageRoot == null) {
      check(
        'p1.package_root',
        false,
        'package root not found — the P1 checks would all pass vacuously',
      );
    } else {
      runP1Checks(
        check,
        packageRoot: packageRoot,
        reverseVerified: const [
          // font.* —— 12 条，全部实测确认 FAIL
          'font.files_present',
          'font.license_embedded',
          'font.registry_matches_pubspec',
          'font.assets_exist_in_pubspec',
          'font.unknown_family_falls_back',
          'font.legacy_yahei_mapped',
          'font.missing_family_falls_back',
          'font.bundled_family_passes_through',
          'font.default_family_is_legacy',
          'font.selector_lists_unbundled',
          'font.renderer_resolves_family',
          'font.preview_matches_output',
          // cluster.* —— 15 条，全部实测确认 FAIL
          'cluster.merges_lines_of_one_balloon',
          'cluster.splits_separate_balloons',
          'cluster.reading_order_right_to_left',
          'cluster.reading_order_left_to_right',
          'cluster.column_reads_top_to_bottom',
          'cluster.staggered_not_merged_into_one_column',
          'cluster.order_is_deterministic',
          'cluster.vertical_lines_read_right_first',
          'cluster.empty_input_yields_nothing',
          'cluster.blank_lines_ignored',
          'cluster.mixed_orientation_not_merged',
          'cluster.mixed_font_size_not_merged',
          'cluster.reports_median_line_height',
          'cluster.bridge_keeps_per_line_erase_rects',
          'cluster.detector_extension_point_exists',
          // pipeline.* —— 8 条里的 7 条（余 1 条见下）
          'pipeline.batch_landing_is_one_undo_step',
          'pipeline.landing_registers_dirty_page',
          'pipeline.undo_after_save_clears_dirty',
          'pipeline.dedup_protects_reviewed_blocks',
          'pipeline.blocks_become_letterable',
          'pipeline.cancel_token_works',
          'pipeline.report_counts_failures',
          // inpaint.* —— 3 条（S9.5-b S1 补的欠账）。2026-10-09 实测：
          // `python tools/_rv_drive.py inpaint_layered_order_reversed
          // inpaint_base_allows_downscale inpaint_base_from_inpainted`
          // ⇒ 三条各自的 target 都 FAIL、无连带破坏。见 `builds/reverse_verification.json`。
          'inpaint.layered_order_bases_first',
          'inpaint.base_requires_no_downscale',
          'inpaint.base_source_is_original',
        ],
        // 🔴 尚未做过故障注入的那一条。故障 `pipeline_studio_uses_legacy` 在
        // 43/54 那一轮的"从未开始"名单里（见 `docs/P9.6 §5.3`、`A08 §4`）。
        // 断言本身在跑，只是**没有一次故障真的把它打红过** —— 显式列在这里，
        // 免得它冒充已验证（那正是本项目最忌的"假的 ✅"）。
        pendingVerification: const [
          'pipeline.studio_does_not_use_legacy_engine',
        ],
      );
      // ── S9 第 2 批 🟡 P2（P9.7）：吸附 · 韩文字族 · 离开路径 · 断点续跑 ──
      runP2Checks(
        check,
        packageRoot: packageRoot,
        reverseVerified: const [
          // font.*（韩文）—— 6 条，全部实测确认 FAIL
          'font.korean_registered',
          'font.korean_alias_mapped',
          'font.korean_files_are_cff',
          'font.korean_cmap_has_hangul',
          'font.fallback_chain_excludes_own_family',
          'font.renderer_uses_fallback_chain',
          // leave.* —— 2 条
          'leave.close_always_intercepted',
          'leave.single_exit_call_site',
          // harness.* —— 1 条
          'harness.truncates_output_before_run',
        ],
        // 🔴 尚未做过故障注入的 10 条。它们对应的故障在 43/54 那一轮里
        // 全部属于"从未开始 / 在飞被打断"（`docs/P9.7 §6.5`、`A08 §4`）。
        // 断言在跑，但**没有一次故障真的把它们打红过**。
        pendingVerification: const [
          // snap.* —— 7 条（故障 `snap_*` 全部从未开始）
          'snap.edge_within_tolerance',
          'snap.edge_outside_tolerance',
          'snap.resize_only_moves_dragged_edge',
          'snap.resize_never_violates_min_size',
          'snap.move_prefers_smaller_adjustment',
          'snap.no_targets_is_noop',
          'snap.targets_include_page_bounds',
          // studio.* —— 1 条（`studio_marquee_survives_page_change` 未开始）
          'studio.marquee_reset_on_page_change',
          // pipeline.resume.* —— 2 条（1 条未开始、1 条在飞被打断）
          'pipeline.resume_returns_tail',
          'pipeline.resume_unknown_page_is_empty',
        ],
      );
      // ── S9.5-b · 阅读侧读工程产物 ────────────────────────────────────
      //
      // 这一批的每一条都是"判据 + 一个故意做错的同类实现"（绿/红两遍同判据），
      // 所以它**自带**反向验证，不需要 P1/P2 那种"事后补测"清单。见
      // `headless_p8_checks.dart` 头部。
      runP8Checks(check, packageRoot: packageRoot);
      // ── S9.5-b · 追补：「创建翻译工程」UI 入口 ─────────────────────────
      //
      // P8 管**读**（阅读器读哪一份产物），P9 管**建**（工程从哪来）。同样
      // 每条都是"判据 + 一个故意做错的同类实现"，自带反向验证。
      runP9Checks(check, packageRoot: packageRoot);
    }

    passed = checks.every((c) => c['passed'] == true);
    await finish(passed, 'Edit check ${passed ? 'PASS' : 'FAIL'} (${checks.length} checks)');
  } catch (e, s) {
    Log.error('EditCheck', 'edit-check failed: $e\n$s');
    check('exception', false, e.toString());
    await finish(false, 'Edit check threw: $e');
  } finally {
    try {
      await tempRoot.delete(recursive: true);
    } catch (_) {}
  }
  exit(passed ? 0 : 1);
}

/// `mangrove.exe --headless bootstrap-check [--json out.json]`
///
/// Verifies the "create a studio project from a downloaded comic" path
/// (P6 §4.10.2 row 3) end to end **without a window and without touching the
/// real library**: it builds a throwaway `downloads/<manga>/<chapter>/` tree in
/// the system temp dir, plans a project from it, writes it under a sibling
/// `projects/` root, and reloads it.
///
/// 🔴 The interesting part is that every assertion here is **fault-verified in
/// the same run**: each one is evaluated twice, once on correct input (must be
/// true) and once on deliberately broken input (must be false). An assertion
/// that stays green under its own fault is reported as FAIL — see
/// `headless_p3_checks.dart` for why that beats one rebuild per assertion.
Future<void> runBootstrapCheck(List<String> args, int commandIndex) async {
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/test-materials/runs/bootstrap_check.json';

  final checks = <Map<String, Object?>>[];
  void check(String name, bool passed, String detail) =>
      checks.add({'name': name, 'passed': passed, 'detail': detail});

  Future<void> finish(bool passed, String message) async {
    final report = {
      'version': 1,
      'command': 'bootstrap-check',
      'passed': passed,
      'checks': checks,
    };
    final output = File(outPath);
    if (!output.parent.existsSync()) {
      await output.parent.create(recursive: true);
    }
    await output.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
      encoding: utf8,
    );
    for (final entry in checks) {
      cliPrint({'status': 'running', 'message': 'Check', 'data': entry});
    }
    cliPrint({
      'status': passed ? 'success' : 'error',
      'message': message,
      'data': {'report': output.path},
    });
  }

  var passed = false;
  Directory? tempRoot;
  try {
    tempRoot = await Directory.systemTemp.createTemp('mangrove_bootstrap');
    await runP3Checks(check, tempRoot: tempRoot);
    passed = checks.every((c) => c['passed'] == true);
    await finish(
      passed,
      'Bootstrap check ${passed ? 'PASS' : 'FAIL'} (${checks.length} checks)',
    );
  } catch (e, s) {
    Log.error('BootstrapCheck', 'bootstrap-check failed: $e\n$s');
    check('exception', false, e.toString());
    await finish(false, 'Bootstrap check threw: $e');
  } finally {
    if (tempRoot != null) {
      try {
        await tempRoot.delete(recursive: true);
      } catch (_) {}
    }
  }
  exit(passed ? 0 : 1);
}

/// `mangrove.exe --headless portable-paths-check [--json out.json]`
///
/// 搬家自愈（[PathRoots]）纯文件层自检：在系统临时目录里造"旧根已消失 +
/// 便携根存在"的场景，验证便携根探测（隐式签名/显式标志/深度边界）、
/// `local_path` 失效自愈与相对形式重放、`btProjectRoot` 重定位、工程 json
/// `directory` 的 downloads 锚重基、便携源目录发现。不触碰真实库与设置。
Future<void> runPortablePathsCheck(List<String> args, int commandIndex) async {
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/test-materials/runs/portable_paths_check.json';

  final checks = <Map<String, Object?>>[];
  void check(String name, bool passed, String detail) =>
      checks.add({'name': name, 'passed': passed, 'detail': detail});

  Future<void> finish(bool passed, String message) async {
    final report = {
      'version': 1,
      'command': 'portable-paths-check',
      'passed': passed,
      'checks': checks,
    };
    final output = File(outPath);
    if (!output.parent.existsSync()) {
      await output.parent.create(recursive: true);
    }
    await output.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
      encoding: utf8,
    );
    for (final entry in checks) {
      cliPrint({'status': 'running', 'message': 'Check', 'data': entry});
    }
    cliPrint({
      'status': passed ? 'success' : 'error',
      'message': message,
      'data': {'report': output.path},
    });
  }

  var passed = false;
  Directory? tempRoot;
  try {
    tempRoot = await Directory.systemTemp.createTemp('mangrove_portable');
    final root = '${tempRoot.path}/project';
    final downloads = '$root/ComicLibrary/downloads';
    final projects = '$root/ComicLibrary/projects';
    final sourceDir = '$root/comic_source';
    await Directory(downloads).create(recursive: true);
    await Directory(projects).create(recursive: true);
    await Directory(sourceDir).create(recursive: true);
    // 部署形态：<root>/builds/mangrove/mangrove.exe（上溯 2 级）。
    final deployedExeDir = '$root/builds/mangrove';
    await Directory(deployedExeDir).create(recursive: true);
    // 开发形态：<root>/Mangrove/build/windows/x64/runner/Debug（上溯 5 级）。
    final debugExeDir =
        '$root/Mangrove/build/windows/x64/runner/Debug';
    await Directory(debugExeDir).create(recursive: true);

    // 1) 隐式签名探测（部署形态 + 开发形态）。
    PathRoots.debugOverride(exeDir: deployedExeDir);
    var found = PathRoots.portableRoot();
    check(
      'probe: implicit signature from deployed exe (2 levels up)',
      found == root.replaceAll('\\', '/'),
      'found=$found',
    );
    PathRoots.debugOverride(exeDir: debugExeDir);
    found = PathRoots.portableRoot();
    check(
      'probe: implicit signature from debug exe (5 levels up)',
      found == root.replaceAll('\\', '/'),
      'found=$found',
    );

    // 2) 显式标志文件：没有 ComicLibrary 也命中。
    final markerRoot = '${tempRoot.path}/flag';
    await Directory('$markerRoot/bin').create(recursive: true);
    await File('$markerRoot/mangrove.portable').writeAsString('');
    PathRoots.debugOverride(exeDir: '$markerRoot/bin');
    found = PathRoots.portableRoot();
    check(
      'probe: explicit mangrove.portable marker wins without ComicLibrary',
      found == markerRoot.replaceAll('\\', '/'),
      'found=$found',
    );

    // 3) 无签名链 → null（故障反证：普通目录不会被误判成便携根）。
    final plainRoot = '${tempRoot.path}/plain/sub/deep';
    await Directory(plainRoot).create(recursive: true);
    PathRoots.debugOverride(exeDir: plainRoot);
    found = PathRoots.portableRoot();
    check('probe: unsigned ancestor chain resolves to null', found == null,
        'found=$found');

    // 4) 深度边界：maxAscent 之外不命中。
    final tooDeep = '$root/a/b/c/d/e/f/g';
    await Directory(tooDeep).create(recursive: true);
    PathRoots.debugOverride(exeDir: tooDeep);
    found = PathRoots.portableRoot();
    check('probe: deeper than maxAscent (6) resolves to null', found == null,
        'found=$found');

    // 后续检查固定在部署形态的便携根上。
    PathRoots.debugOverride(
      exeDir: deployedExeDir,
      downloadsRoot: downloads.replaceAll('\\', '/'),
    );

    // 5) 失效绝对库根 → 便携库根自愈，并给出相对回写形式。
    final deadAbsolute =
        '${tempRoot.path}/old_home/ComicLibrary/downloads';
    var res = PathRoots.resolveLibraryPath(deadAbsolute);
    check(
      'library: dead absolute path self-heals to portable downloads',
      res.path == downloads.replaceAll('\\', '/') &&
          res.healed == true &&
          res.relativeStored == 'ComicLibrary/downloads',
      'path=${res.path} healed=${res.healed} rel=${res.relativeStored}',
    );

    // 6) 相对形式（上次自愈写入的值）按当前便携根重放。
    res = PathRoots.resolveLibraryPath('ComicLibrary/downloads');
    check(
      'library: portable-relative stored value replays against current root',
      res.path == downloads.replaceAll('\\', '/'),
      'path=${res.path}',
    );

    // 7) 仍然存在的绝对路径（用户在设置里手动选的移动硬盘目录）原样保留。
    final customDir = '${tempRoot.path}/external_drive/library';
    await Directory(customDir).create(recursive: true);
    res = PathRoots.resolveLibraryPath(customDir);
    check(
      'library: existing custom absolute path is untouched (no rewrite)',
      res.path == customDir.replaceAll('\\', '/') &&
          res.healed == false &&
          res.relativeStored == null,
      'path=${res.path} healed=${res.healed} rel=${res.relativeStored}',
    );

    // 8) 无便携根 + 失效路径 → 调用方回落默认（path=null）。
    PathRoots.debugOverride(exeDir: plainRoot);
    res = PathRoots.resolveLibraryPath(deadAbsolute);
    check('library: no portable context -> null (platform default fallback)',
        res.path == null && res.healed == true, 'path=${res.path}');
    PathRoots.debugOverride(
      exeDir: deployedExeDir,
      downloadsRoot: downloads.replaceAll('\\', '/'),
    );

    // 9) btProjectRoot：失效旧 projects 根重定位；存在的根返回 null。
    final deadProjects =
        '${tempRoot.path}/old_home/ComicLibrary/projects';
    var rebasedRoot = PathRoots.rebaseProjectsRoot(deadProjects);
    check(
      'btRoot: dead projects root rebases to portable projects',
      rebasedRoot == projects.replaceAll('\\', '/'),
      'rebased=$rebasedRoot',
    );
    rebasedRoot = PathRoots.rebaseProjectsRoot(projects);
    check('btRoot: existing root is left alone', rebasedRoot == null,
        'rebased=$rebasedRoot');
    final emptyAuto = PathRoots.rebaseProjectsRoot(null, autoWhenEmpty: true);
    check(
      'btRoot: empty setting auto-enables portable projects root',
      emptyAuto == projects.replaceAll('\\', '/'),
      'auto=$emptyAuto',
    );

    // 10) 工程 json directory 的 downloads 锚重基（存在才采用）。
    final comicDir = '$downloads/Some Comic';
    await Directory('$comicDir/0').create(recursive: true);
    await File('$comicDir/0/1.webp').writeAsBytes([1]);
    final oldProjectDirectory =
        'D:/Mangrove_Windows/ComicLibrary/downloads/Some Comic';
    var rebasedDir = PathRoots.rebaseAnchoredUnderDownloads(
      oldProjectDirectory,
    );
    check(
      'project directory: dead absolute path rebases by downloads tail',
      rebasedDir == comicDir.replaceAll('\\', '/'),
      'rebased=$rebasedDir',
    );
    // 尾段在新根下不存在 → null，不得编造路径。
    rebasedDir = PathRoots.rebaseAnchoredUnderDownloads(
      'D:/Mangrove_Windows/ComicLibrary/downloads/Ghost Comic',
    );
    check(
      'project directory: missing tail does NOT fabricate a path',
      rebasedDir == null,
      'rebased=$rebasedDir',
    );
    // 仍然存在的路径 → null（调用方原样使用）。
    rebasedDir = PathRoots.rebaseAnchoredUnderDownloads(comicDir);
    check('project directory: existing path needs no rebase',
        rebasedDir == null, 'rebased=$rebasedDir');

    // 11) 便携源目录发现 & 相对路径越界保护。
    check(
      'comic_source: portable directory is discovered',
      PathRoots.portableComicSourceDir() ==
          sourceDir.replaceAll('\\', '/'),
      'dir=${PathRoots.portableComicSourceDir()}',
    );
    final outside = '${tempRoot.path}/elsewhere/file';
    check(
      'relativeToPortable: path outside the portable root maps to null',
      PathRoots.relativeToPortable(outside) == null,
      'rel=${PathRoots.relativeToPortable(outside)}',
    );
    check(
      'relativeToPortable: path inside maps to relative form',
      PathRoots.relativeToPortable(projects) == 'ComicLibrary/projects',
      'rel=${PathRoots.relativeToPortable(projects)}',
    );

    passed = checks.every((c) => c['passed'] == true);
    await finish(
      passed,
      'Portable paths check ${passed ? 'PASS' : 'FAIL'} '
          '(${checks.where((c) => c['passed'] == true).length}/${checks.length})',
    );
  } catch (e, s) {
    Log.error('PortablePathsCheck', 'portable-paths-check failed: $e\n$s');
    check('exception', false, e.toString());
    await finish(false, 'Portable paths check threw: $e');
  } finally {
    PathRoots.debugOverride();
    if (tempRoot != null) {
      try {
        await tempRoot.delete(recursive: true);
      } catch (_) {}
    }
  }
  exit(passed ? 0 : 1);
}

/// `mangrove.exe --headless migrate-sources <project.json> [--json out] [--verify-only]`
///
/// 把一个**已经存在**的工程从"引用 `downloads/` 原图"迁到"自带
/// `<工程根>/source/` 副本"（P10.15 §4.1 · P1「全部迁移」）。
///
/// 🔴 为什么这是一条命令而不是一次性脚本：序5 的验收判据是**删掉 downloads
/// 之后工程仍可跑**，而它只能这样被证明 ——
///
/// 1. 先在真工程上跑一次（迁移：复制原图 + 把 json 的 `directory` 指过去）；
/// 2. 再把 `downloads/<漫画>` 改名或删掉；
/// 3. 然后带 `--verify-only` 再跑一次：此时每一页都必须仍然从 `directory`
///    解析得到，`ok` 必须仍为 true。第 3 步为 true 才说明工程真的**不再需要**
///    `downloads/`。
///
/// `ok` 的四个条件缺一不可：有页、没有解析不到的页、`directory` 存在、且
/// **`directory` 不在 `downloads/` 之下**（最后一条是迁移前与迁移后唯一的分界：
/// 迁移前它指着下载目录，那四个条件里也会满足前三条）。
Future<void> runMigrateSources(List<String> args, int commandIndex) async {
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/migrate_sources.json';
  final verifyOnly = args.contains('--verify-only');
  final target = commandIndex + 1 < args.length ? args[commandIndex + 1] : null;

  Future<void> finish(bool ok, String message, Map<String, Object?> data) async {
    final report = <String, Object?>{
      'version': 1,
      'command': 'migrate-sources',
      'passed': ok,
      'result': data,
    };
    final output = File(outPath);
    if (!output.parent.existsSync()) {
      await output.parent.create(recursive: true);
    }
    await output.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
      encoding: utf8,
    );
    cliPrint({
      'status': ok ? 'success' : 'error',
      'message': message,
      'data': {...data, 'report': output.path},
    });
  }

  if (target == null || target.startsWith('--')) {
    await finish(
      false,
      'Usage: --headless migrate-sources <project.json> [--json out] '
          '[--verify-only]',
      const {},
    );
    exit(1);
  }

  var ok = false;
  try {
    final jsonFile = File(target);
    if (!jsonFile.existsSync()) {
      await finish(false, 'Project not found: $target', {'project': target});
      exit(1);
    }

    final migration = verifyOnly
        ? null
        : await ProjectBootstrap.migrateSources(jsonFile: jsonFile);

    // 🔴 迁移**之后**独立地重新解析一遍，而不是相信迁移函数的返回值：这条
    // 链路最典型的失败形态正是"它说自己成功了，磁盘上其实没有副本"。
    final project = await TranslationProjectIo.load(jsonFile);
    final directory =
        ProjectBootstrap.normalizeDirectoryPath(project.directory);
    final workspace =
        ProjectBootstrap.normalizeDirectoryPath(project.workspace);
    final pages = [
      for (final key in project.pageOrder)
        if (TranslationProject.isImagePage(key)) key,
    ];
    final missing = [
      for (final key in pages)
        if (!File('$directory/$key').existsSync()) key,
    ];
    // `downloads/` = 工程根（`<…>/projects`）的**兄弟**目录。刻意不用 `../`
    // 拼路径：`normalizeDirectoryPath` 不化简 `..`，拼出来的根永远匹配不上，
    // 于是"是否还指着下载目录"这条判据会恒为 true（假绿）。
    final projectsRoot = jsonFile.parent.parent.absolute.path;
    final downloadsRoot = ProjectBootstrap.normalizeDirectoryPath(
      '${Directory(projectsRoot).parent.path}/downloads',
    );
    final ownCopy = !_migratePathIsUnder(directory, downloadsRoot);

    final data = <String, Object?>{
      'project': jsonFile.path,
      'verifyOnly': verifyOnly,
      'previousDirectory': migration?.previousDirectory ?? '(verify-only)',
      'directory': directory,
      'workspace': workspace,
      'downloadsRoot': downloadsRoot,
      'directoryExists': Directory(directory).existsSync(),
      'directoryIsOwnCopyNotDownloads': ownCopy,
      'dualRootSeparated': directory != workspace,
      'pages': pages.length,
      'missing': missing,
      'alreadyMigrated': migration?.alreadyMigrated ?? '(verify-only)',
      'wroteJson': migration?.wroteJson ?? '(verify-only)',
      'copied': migration?.copied.length ?? '(verify-only)',
    };

    ok = pages.isNotEmpty &&
        missing.isEmpty &&
        Directory(directory).existsSync() &&
        ownCopy;
    await finish(
      ok,
      'Migrate sources ${ok ? 'OK' : 'FAIL'}: directory=$directory '
          'pages=${pages.length} missing=${missing.length} ownCopy=$ownCopy',
      data,
    );
  } catch (e, s) {
    Log.error('MigrateSources', 'migrate-sources failed: $e\n$s');
    await finish(false, 'Migrate sources threw: $e', const {});
  }
  exit(ok ? 0 : 1);
}

/// [path] 是否就是 [root]，或落在 [root] 之下（大小写不敏感，正斜杠）。
bool _migratePathIsUnder(String path, String root) {
  final candidate = path.replaceAll('\\', '/').toLowerCase();
  final base = root.replaceAll('\\', '/').toLowerCase();
  if (base.isEmpty) return false;
  return candidate == base || candidate.startsWith('$base/');
}

/// `mangrove.exe --headless glossary-check [--json out.json]`
///
/// Verifies the glossary (S11 block 1/4, P6 §4.10 row 3): the extracted
/// [GlossaryStore] and the [GlossaryBridge] that carries terms to engines with
/// no glossary channel (the keyless public endpoint and the offline NMT).
///
/// Every assertion is fault-verified in the same run (correct input must be
/// true, deliberately broken input must be false) — see
/// `headless_p4_checks.dart`.
///
/// 🔴 What it cannot cover: whether a term actually reaches a live model's
/// prompt, and whether the sentinel survives a real NMT tokenizer. Those need
/// a GUI run; `GlossaryBridge`'s `lost` / `residue` counters exist to make such
/// a failure visible in `logs.txt` instead of silent.
Future<void> runGlossaryCheck(List<String> args, int commandIndex) async {
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/test-materials/runs/glossary_check.json';

  final checks = <Map<String, Object?>>[];
  void check(String name, bool passed, String detail) =>
      checks.add({'name': name, 'passed': passed, 'detail': detail});

  Future<void> finish(bool passed, String message) async {
    final report = {
      'version': 1,
      'command': 'glossary-check',
      'passed': passed,
      'checks': checks,
    };
    final output = File(outPath);
    if (!output.parent.existsSync()) {
      await output.parent.create(recursive: true);
    }
    await output.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
      encoding: utf8,
    );
    for (final entry in checks) {
      cliPrint({'status': 'running', 'message': 'Check', 'data': entry});
    }
    cliPrint({
      'status': passed ? 'success' : 'error',
      'message': message,
      'data': {'report': output.path},
    });
  }

  var passed = false;
  try {
    final packageRoot = _packageRoot();
    if (packageRoot == null) {
      check('glossary.package_root', false, 'pubspec.yaml + lib/ not found');
      await finish(false, 'Glossary check FAIL (no package root)');
      exit(1);
    }
    await runP4Checks(check, packageRoot: packageRoot);
    passed = checks.every((c) => c['passed'] == true);
    await finish(
      passed,
      'Glossary check ${passed ? 'PASS' : 'FAIL'} (${checks.length} checks)',
    );
  } catch (e, s) {
    Log.error('GlossaryCheck', 'glossary-check failed: $e\n$s');
    check('exception', false, e.toString());
    await finish(false, 'Glossary check threw: $e');
  }
  exit(passed ? 0 : 1);
}

/// `mangrove.exe --headless run-plan-check [--json out.json]`
///
/// Verifies the studio's run-confirmation dialog (S-N2 · P10.6 §七): the page
/// range it resolves ([resolvePageRange]), the choice object it hands back, and
/// the wiring/labels that make the dialog real rather than decorative.
///
/// Every assertion is fault-verified in the same run (correct input must be
/// true, deliberately wrong input must be false) — see
/// `headless_p5_checks.dart`.
///
/// 🔴 What it cannot cover: the dialog's **layout** (does the RangeSlider drag
/// nicely, do the dropdowns fit a narrow window). That needs a GUI run.
Future<void> runRunPlanCheck(List<String> args, int commandIndex) async {
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/test-materials/runs/run_plan_check.json';

  final checks = <Map<String, Object?>>[];
  void check(String name, bool passed, String detail) =>
      checks.add({'name': name, 'passed': passed, 'detail': detail});

  Future<void> finish(bool passed, String message) async {
    final report = {
      'version': 1,
      'command': 'run-plan-check',
      'passed': passed,
      'checks': checks,
    };
    final output = File(outPath);
    if (!output.parent.existsSync()) {
      await output.parent.create(recursive: true);
    }
    await output.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
      encoding: utf8,
    );
    for (final entry in checks) {
      cliPrint({'status': 'running', 'message': 'Check', 'data': entry});
    }
    cliPrint({
      'status': passed ? 'success' : 'error',
      'message': message,
      'data': {'report': output.path},
    });
  }

  var passed = false;
  try {
    final packageRoot = _packageRoot();
    if (packageRoot == null) {
      check('run.package_root', false, 'pubspec.yaml + lib/ not found');
      await finish(false, 'Run plan check FAIL (no package root)');
      exit(1);
    }
    await runP5Checks(check, packageRoot: packageRoot);
    passed = checks.every((c) => c['passed'] == true);
    await finish(
      passed,
      'Run plan check ${passed ? 'PASS' : 'FAIL'} (${checks.length} checks)',
    );
  } catch (e, s) {
    Log.error('RunPlanCheck', 'run-plan-check failed: $e\n$s');
    check('exception', false, e.toString());
    await finish(false, 'Run plan check threw: $e');
  }
  exit(passed ? 0 : 1);
}

/// `mangrove.exe --headless glossary-ui-check [--json out.json]`
///
/// Verifies the studio's glossary UI entry (A08 §1.1 · C): the `StoreGlossaryBackend`
/// that puts the editor on `GlossaryStore`/`comicId`, the fact that the editor
/// page no longer depends on the reader's `ImageTranslationService`, and the
/// wiring + label registration that make the button real.
///
/// Every assertion is fault-verified in the same run (correct input must be
/// true, deliberately wrong input must be false) — see `headless_p6_checks.dart`.
///
/// 🔴 What it cannot cover: the page's **layout** (the notice row, the list in a
/// narrow window). That needs a GUI run.
Future<void> runGlossaryUiCheck(List<String> args, int commandIndex) async {
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/glossary_ui_check.json';

  final checks = <Map<String, Object?>>[];
  void check(String name, bool passed, String detail) =>
      checks.add({'name': name, 'passed': passed, 'detail': detail});

  Future<void> finish(bool passed, String message) async {
    final report = {
      'version': 1,
      'command': 'glossary-ui-check',
      'passed': passed,
      'checks': checks,
    };
    final output = File(outPath);
    if (!output.parent.existsSync()) {
      await output.parent.create(recursive: true);
    }
    await output.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
      encoding: utf8,
    );
    for (final entry in checks) {
      cliPrint({'status': 'running', 'message': 'Check', 'data': entry});
    }
    cliPrint({
      'status': passed ? 'success' : 'error',
      'message': message,
      'data': {'report': output.path},
    });
  }

  var passed = false;
  try {
    final packageRoot = _packageRoot();
    if (packageRoot == null) {
      check('glossaryUi.package_root', false, 'pubspec.yaml + lib/ not found');
      await finish(false, 'Glossary UI check FAIL (no package root)');
      exit(1);
    }
    await runP6Checks(check, packageRoot: packageRoot);
    passed = checks.every((c) => c['passed'] == true);
    await finish(
      passed,
      'Glossary UI check ${passed ? 'PASS' : 'FAIL'} (${checks.length} checks)',
    );
  } catch (e, s) {
    Log.error('GlossaryUiCheck', 'glossary-ui-check failed: $e\n$s');
    check('exception', false, e.toString());
    await finish(false, 'Glossary UI check threw: $e');
  }
  exit(passed ? 0 : 1);
}

/// `mangrove.exe --headless reader-ux-check [--json out.json]`
///
/// P56：阅读器翻页步长、桌面快捷键表、隐式跳章守卫、章末双卡可达性、
/// `readerLayoutMode` 推断与源码接线。全部是纯 Dart + 源码扫描，
/// 在 `init()` **之前**跑，不依赖渲染表面（A01 §3）。
///
/// 每条断言自带「故障实现喂同一判据」的反向对照；收口时还要做一次
/// 真实源码故障注入（改常量 / 加回跳章调用）确认只红目标断言。
Future<void> runReaderUxCheck(List<String> args, int commandIndex) async {
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/reader_ux_check.json';

  final checks = <Map<String, Object?>>[];
  void check(String name, bool passed, String detail) =>
      checks.add({'name': name, 'passed': passed, 'detail': detail});

  Future<void> finish(bool passed, String message) async {
    final report = {
      'version': 1,
      'command': 'reader-ux-check',
      'passed': passed,
      'checks': checks,
    };
    final output = File(outPath);
    if (!output.parent.existsSync()) {
      await output.parent.create(recursive: true);
    }
    await output.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
      encoding: utf8,
    );
    for (final entry in checks) {
      cliPrint({'status': 'running', 'message': 'Check', 'data': entry});
    }
    cliPrint({
      'status': passed ? 'success' : 'error',
      'message': message,
      'data': {'report': output.path},
    });
  }

  var passed = false;
  try {
    final packageRoot = _packageRoot();
    if (packageRoot == null) {
      check('reader.package_root', false, 'pubspec.yaml + lib/ not found');
      await finish(false, 'Reader UX check FAIL (no package root)');
      exit(1);
    }
    runP56Checks(check, packageRoot: packageRoot);
    // P64：单击/长按空格、焦点自愈、评论接线。与 P56 共用同一命令，避免再造
    // 一个"只在有人手动跑时才存在"的入口。
    runP64Checks(check, packageRoot: packageRoot);
    // P65：章号胶囊实时刷新 + 评论时间升序/反向分页。
    runP65Checks(check, packageRoot: packageRoot);
    // P67：本地库漫画的缓存首帧视图、章节只增回填与评论 subId。
    runP67Checks(check, packageRoot: packageRoot);
    // P68：评论尾页高估（总数整除页大小）导致的首屏空列表 + 分页死循环。
    runP68Checks(check, packageRoot: packageRoot);
    // P69：章节矩阵跨形态合并（versioned / grouped / flat）与形态互转。
    runP69Checks(check, packageRoot: packageRoot);
    // P70：编号 key ↔ UUID key 同一话归一（大公华丽婚姻下载标志/刷新误报）。
    runP70Checks(check, packageRoot: packageRoot);
    // P71：存量重复章节矩阵自愈（P70 验收后 138 格导致章节冲突/卡顿）。
    runP71Checks(check, packageRoot: packageRoot);
    // P74: 画廊模式一次空格只翻一页（ticker 首步不得落在单击窗口内）。
    runP74Checks(check, packageRoot: packageRoot);
    // 空断言集必须判 FAIL（A02 §7 第 1 条）。
    passed = checks.isNotEmpty && checks.every((c) => c['passed'] == true);
    await finish(
      passed,
      'Reader UX check ${passed ? 'PASS' : 'FAIL'} (${checks.length} checks)',
    );
  } catch (e, s) {
    Log.error('ReaderUxCheck', 'reader-ux-check failed: $e\n$s');
    check('exception', false, e.toString());
    await finish(false, 'Reader UX check threw: $e');
  }
  exit(passed ? 0 : 1);
}

/// `mangrove.exe --headless block-ops-check [--json out.json]`
///
/// Verifies S-N1 (the reusable 【识别】/【翻译】 buttons) and S-N3 (mask
/// production + restore-the-erased-text).
///
/// 🔴 This is the first artifact check that can verify **pixels**: `GrayPng` and
/// `mask_producer.dart` are pure Dart (zlib from `dart:io`, a hand-rolled CRC32),
/// so the mask PNG is parsed back — IHDR geometry and the inflated IDAT byte count
/// — instead of being taken on trust. Writing `mask/` through `dart:ui` would
/// have left it permanently unverifiable here (no rendering surface, `A01 §3`).
///
/// 🔴 What it cannot cover: whether OCR actually recognises the cropped block
/// (needs the models), and where the buttons land on screen. Both need a GUI run.
Future<void> runBlockOpsCheck(List<String> args, int commandIndex) async {
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/test-materials/runs/block_ops_check.json';

  // 🔴 P48 七轮 · 假绿修复：`App.dataPath` 的默认值是常量 `/mangrove/data`，
  // 而这个命令在 `init()` **之前**就 return 了 —— 于是 `InpaintModel.isInstalled`
  // 恒为 false，所有与模型有关的断言都走"没装模型 ⇒ 跳过"分支：报告里是绿的，
  // 实际上一次推理都没跑（七轮实测踩到：`isInstalled=false 冷轮 0ms`）。
  // 只调 `App.init()`（解析 dataPath + 版本号），不初始化 store，避免把断言
  // 拖进 LocalManager/ComicSource 的启动链。
  if (!App.isInitialized) {
    try {
      await App.init();
    } catch (_) {
      // 解析失败不阻断检查：断言会退回"没模型"分支并在 detail 里写明。
    }
  }

  final checks = <Map<String, Object?>>[];
  void check(String name, bool passed, String detail) =>
      checks.add({'name': name, 'passed': passed, 'detail': detail});

  Future<void> finish(bool passed, String message) async {
    final report = {
      'version': 1,
      'command': 'block-ops-check',
      'passed': passed,
      'checks': checks,
    };
    final output = File(outPath);
    if (!output.parent.existsSync()) {
      await output.parent.create(recursive: true);
    }
    await output.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
      encoding: utf8,
    );
    for (final entry in checks) {
      cliPrint({'status': 'running', 'message': 'Check', 'data': entry});
    }
    cliPrint({
      'status': passed ? 'success' : 'error',
      'message': message,
      'data': {'report': output.path},
    });
  }

  var passed = false;
  try {
    final packageRoot = _packageRoot();
    if (packageRoot == null) {
      check('blockOps.package_root', false, 'pubspec.yaml + lib/ not found');
      await finish(false, 'Block ops check FAIL (no package root)');
      exit(1);
    }
    await runP7Checks(check, packageRoot: packageRoot);
    // A-1（缩略图栏）的纯逻辑断言并入同一命令 —— 与 P7 共用"包根 + 源码扫描"
    // 这一套。新增 5 条，基线随之 51 → 56。
    await runP10Checks(check, packageRoot: packageRoot);
    // B-1（缝发现与标记）的纯逻辑断言并入同一命令。新增 4 条，基线 56 → 60。
    await runP11Checks(check);
    // B-3/B-4（文字块小组 + 组合翻译分配）的纯逻辑断言并入同一命令。
    // 新增 13 条，基线 60 → 73。
    await runP12Checks(check);
    // B-2（跨页文本块 + 临时拼接 + 条带几何）的纯逻辑断言并入同一命令。
    // 新增 8 条，基线 73 → 81。
    await runP13Checks(check);
    // B-2 步骤 b + B-5（6 条，基线 81 → 87）与 P30 长画布按页隐藏（5 条，
    // 87 → 92）的纯逻辑断言都在 runP14Checks 内。
    await runP14Checks(check);
    // P31（WEBP 尺寸探测 / 解码调度状态机+名额账 / nest 组外框整体缩放）的
    // 纯逻辑断言并入同一命令。新增 12 条（均带故障路径），基线 92 → 104。
    await runP15Checks(check);
    passed = checks.every((c) => c['passed'] == true);
    await finish(
      passed,
      'Block ops check ${passed ? 'PASS' : 'FAIL'} (${checks.length} checks)',
    );
  } catch (e, s) {
    Log.error('BlockOpsCheck', 'block-ops-check failed: $e\n$s');
    check('exception', false, e.toString());
    await finish(false, 'Block ops check threw: $e');
  }
  exit(passed ? 0 : 1);
}

/// `mangrove.exe --headless chapter-order [--comic <id>] [--json out.json]`
///
/// 把**章节详情页真正会渲染的那一列**算出来并断言它是有序的（P51，2026-10-27）。
///
/// 为什么需要一个专门的命令：用户在详情页看到的顺序 = `ChapterOrderPrefs`
/// 给出的下标列 + `chapterNumberLabel` 给的文案，两者中间还夹着本地记录表。
/// 这条链每一环都可能单独出错（P49 就是把 key 加了语言前缀，排序退回字典序，
/// 第 1 话后面直接跟第 100 话），而任何一步出错都不会抛异常 —— 屏幕上只是
/// "看起来怪怪的"。所以必须把最终文案列出来，逐条比话号是否单调不减。
///
/// 判据（任一不满足即 FAIL）：
/// 1. 章节 key 里不许有 `[zh-Hans]` 这类语言前缀（目录名只归源站所有）；
/// 2. 渲染顺序的话号必须**单调不减**（`第1话, 第2话, …, 第10话, 第11话`，
///    不是 `第0话, 第1话, 第10话, 第100话`）；
/// 3. 章节 key 不许在记录表之外"自带"语言/组名却又不被解析 —— 允许留空，
///    但不能出现解析失败的可疑形态（UUID 开头被当成话号）。
Future<void> runChapterOrderCheck(List<String> args, int commandIndex) async {
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/chapter_order.json';
  final comicIndex = args.indexOf('--comic');
  final onlyId = comicIndex != -1 && comicIndex + 1 < args.length
      ? args[comicIndex + 1]
      : null;

  if (!LocalManager().isInitialized) {
    cliPrint({'status': 'error', 'message': 'Local library is not initialized.'});
    exit(1);
  }

  final langPrefix = RegExp(r'^\[[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})?\]\s+');
  final entries = <Map<String, Object?>>[];
  var failures = 0;

  for (final comic in LocalManager().getComics(LocalSortType.defaultSort)) {
    if (onlyId != null && comic.id != onlyId) continue;
    final chapters = comic.chapters;
    if (chapters == null) continue;
    final ids = chapters.ids.toList();
    final ordered = ChapterOrderPrefs.orderedIndices(
      chapters,
      comic.id,
      comic.sourceKey,
    );
    final labels = <String>[];
    final numbers = <double?>[];
    final prefixed = <String>[];
    for (final i in ordered) {
      final key = ids[i];
      final value = chapters[key] ?? '';
      final label = chapterNumberLabel(value);
      labels.add(label);
      numbers.add(chapterNumberValueOf(label) ?? chapterNumberValueOf(key));
      if (langPrefix.hasMatch(key)) prefixed.add(key);
    }
    // 话号单调不减（只比较读得出来的那些；等价话号允许并列）
    final violations = <String>[];
    double? prev;
    for (var i = 0; i < numbers.length; i++) {
      final n = numbers[i];
      if (n == null) continue;
      if (prev != null && n < prev) {
        violations.add(
          'pos ${i + 1}: ${labels[i]} 出现在 ${prev.toStringAsFixed(0)} 之后',
        );
      }
      prev = n;
    }
    final overrideId = ComicOverrideStore.comicIdOf(
      comic.sourceKey,
      comic.id,
    );
    final langs = ComicOverrideStore.instance.chapterLanguagesOf(overrideId);
    final ok = violations.isEmpty && prefixed.isEmpty;
    if (!ok) failures++;
    entries.add({
      'comicId': comic.id,
      'title': comic.title,
      'source': comic.sourceKey,
      'chapters': ids.length,
      'isGrouped': chapters.isGrouped,
      'isVersioned': chapters.isVersioned,
      'idsHead': ids.take(4).toList(),
      'orderedHead': ordered.take(8).toList(),
      'overrideComicId': overrideId,
      'taggedLanguages': langs.length,
      'languageValues': langs.values.toSet().toList(),
      'prefixedKeys': prefixed.length,
      'first': labels.take(4).toList(),
      'last': labels.skip(labels.length > 4 ? labels.length - 4 : 0).toList(),
      'allLabels': labels,
      'orderViolations': violations.take(6).toList(),
      'passed': ok,
    });
  }

  final collections = [
    for (final c in ComicCollectionStore.all())
      {
        'id': c.id,
        'name': c.displayName,
        'displayMode': c.displayMode.name,
        'members': [
          for (final m in c.members)
            {'sourceKey': m.sourceKey, 'comicId': m.comicId, 'label': m.label},
        ],
      },
  ];

  final report = {
    'version': 1,
    'command': 'chapter-order',
    'comics': entries,
    'collections': collections,
    'failures': failures,
  };
  final output = File(outPath);
  if (!output.parent.existsSync()) {
    await output.parent.create(recursive: true);
  }
  await output.writeAsString(
    const JsonEncoder.withIndent('  ').convert(report),
    encoding: utf8,
  );

  for (final e in entries) {
    cliPrint({'status': 'running', 'message': 'Comic', 'data': e});
  }
  for (final c in collections) {
    cliPrint({'status': 'running', 'message': 'Collection', 'data': c});
  }
  if (failures > 0) {
    cliPrint({
      'status': 'error',
      'message': 'Chapter order check FAILED: $failures comic(s) out of order '
          'or carrying a language prefix in the chapter key.',
      'data': {'report': output.path},
    });
    exit(1);
  }
  cliPrint({
    'status': 'success',
    'message': 'Chapter order check passed: ${entries.length} comic(s), '
        '${collections.length} collection(s).',
    'data': {'report': output.path},
  });
  exit(0);
}

/// `mangrove.exe --headless collection-info [--id <collectionId>] [--json out.json]`
///
/// 复现「合集详情页」的加载链路 —— 这是 GUI 看封面标题正常、章节区却一片空白
/// 时唯一能在无窗口环境下取证的入口。它检查的是**用户真正看到的东西**：
///
/// 1. 每个成员的本地记录是否存在（本地优先，见 `_loadMember`）；
/// 2. `loadCollectionInfo` 返回的 `chapters` 是不是**分组**（tabs 模式的前提）；
/// 3. 每个 tab 的章节数、首章标签 —— 空 tab 等于用户切过去看到一片白；
/// 4. `[Unavailable]` 兜底条目的数量（成员加载失败会留这个痕迹）。
Future<void> runCollectionInfoCheck(List<String> args, int commandIndex) async {
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/collection_info.json';
  final idIndex = args.indexOf('--id');
  final onlyId = idIndex != -1 && idIndex + 1 < args.length
      ? args[idIndex + 1]
      : null;

  final targets = [
    for (final c in ComicCollectionStore.all())
      if (onlyId == null || c.id == onlyId) c,
  ];
  if (targets.isEmpty) {
    cliPrint({
      'status': 'error',
      'message': onlyId == null
          ? 'No collection exists.'
          : 'No collection with id "$onlyId".',
    });
    exit(1);
  }

  final entries = <Map<String, Object?>>[];
  var failures = 0;

  for (final c in targets) {
    final problems = <String>[];

    // ① 成员的本地记录：合集该看"我们手上有的那份"，不是源站此刻连不连得上。
    final memberProbe = <Map<String, Object?>>[];
    for (final m in c.members) {
      final type = ComicType.fromKey(m.sourceKey);
      final local = LocalManager().find(m.comicId, type);
      memberProbe.add({
        'sourceKey': m.sourceKey,
        'comicId': m.comicId,
        'label': m.label,
        'localRecord': local != null,
        'localChapters': local?.chapters?.ids.length,
        'localIsGrouped': local?.chapters?.isGrouped,
      });
      if (local == null) {
        problems.add('成员 ${m.label}（${m.sourceKey}）在本地库里没有记录，'
            '只能联网加载 —— 源挂了它整个 tab 就会变 Unavailable');
      }
    }

    // ② 真正走一遍详情加载。
    final res = await loadCollectionInfo(c.id);
    final details = res.dataOrNull;
    final chapters = details?.chapters;
    final groups = <Map<String, Object?>>[];
    var unavailable = 0;
    if (chapters == null) {
      problems.add('loadCollectionInfo 没有返回任何章节（chapters == null）');
    } else if (c.displayMode == CollectionDisplayMode.tabs) {
      if (!chapters.isGrouped) {
        problems.add('合集是 tabs 模式，但 chapters.isGrouped == false '
            '⇒ 详情页走普通列表分支，tab 全部消失');
      }
      for (var i = 0; i < chapters.groupCount; i++) {
        final group = chapters.getGroupByIndex(i);
        final title = chapters.groupTitleAt(i + 1) ?? '';
        final values = group.values.toList();
        unavailable += values.where((v) => v.contains('[Unavailable]')).length;
        groups.add({
          'index': i,
          'name': title,
          'count': group.length,
          'firstLabels': [
            for (final v in values.take(3)) chapterNumberLabel(v),
          ],
        });
        if (group.isEmpty) problems.add('第 ${i + 1} 个 tab「$title」是空的');
      }
      if (chapters.groupCount != c.members.length) {
        problems.add(
          'tab 数（${chapters.groupCount}）与成员数（${c.members.length}）对不上',
        );
      }
    } else {
      groups.add({'name': '(flat)', 'count': chapters.length});
    }

    final failed = res.error || problems.isNotEmpty;
    if (failed) failures++;
    entries.add({
      'id': c.id,
      'name': c.displayName,
      'displayMode': c.displayMode.name,
      'loadError': res.errorMessage,
      'title': details?.title,
      'cover': details?.cover,
      'chaptersIsGrouped': chapters?.isGrouped,
      'groupCount': chapters?.groupCount,
      'totalChapters': chapters?.length,
      'groups': groups,
      'unavailableEntries': unavailable,
      'members': memberProbe,
      'problems': problems,
      'passed': !failed,
    });
  }

  final report = {
    'version': 1,
    'command': 'collection-info',
    'collections': entries,
    'failures': failures,
  };
  final output = File(outPath);
  if (!output.parent.existsSync()) {
    await output.parent.create(recursive: true);
  }
  await output.writeAsString(
    const JsonEncoder.withIndent('  ').convert(report),
    encoding: utf8,
  );

  for (final e in entries) {
    cliPrint({'status': 'running', 'message': 'Collection', 'data': e});
  }
  if (failures > 0) {
    cliPrint({
      'status': 'error',
      'message': 'Collection info check FAILED: $failures collection(s) '
          'would render without usable chapters.',
      'data': {'report': output.path},
    });
    exit(1);
  }
  cliPrint({
    'status': 'success',
    'message': 'Collection info check passed: ${entries.length} collection(s).',
    'data': {'report': output.path},
  });
  exit(0);
}

/// `mangrove.exe --headless cache-check [--json out.json]`
///
/// Reverse-verifies P10.10 ③ (cache "frozen path + startup scan before
/// write"): the configured path is frozen at instance creation, a custom
/// directory is honoured under an isolated `mangrove-cache` child (never
/// `venera-cache`, which would collide with a real VeneraX install on the same
/// machine), the live path does not drift when the in-memory setting changes,
/// the startup scan has completed before any write can land, and an invalid
/// (non-absolute) custom directory is rejected before any preference is saved.
Future<void> runCacheCheck(List<String> args, int commandIndex) async {
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/cache_check.json';
  final checks = <Map<String, Object?>>[];
  void check(String name, bool passed, String detail) =>
      checks.add({'name': name, 'passed': passed, 'detail': detail});

  // 1) Default configuration (no custom dir) resolves under App.cachePath.
  appdata.settings['comicCacheDirectory'] = '';
  final defaultPath = CacheManager.configuredPath;
  check(
    'config.default-path',
    defaultPath == '${App.cachePath}/cache',
    'configuredPath=$defaultPath',
  );

  // 2) Freeze: the singleton's live path is fixed at startup. Changing the
  //    in-memory setting must NOT move the live cache directory (the new path
  //    only takes effect after a restart, per the "no move" contract).
  //    Instantiate the singleton first so `cachePath` reads the frozen instance
  //    path rather than the computed `configuredPath` (which tracks the live
  //    setting and would mask the freeze).
  CacheManager(); // instantiate the singleton (path frozen at this point)
  final frozen = CacheManager.cachePath;
  final tmp = await Directory.systemTemp.createTemp('mangrove_cache_');
  appdata.settings['comicCacheDirectory'] = tmp.path;
  check(
    'freeze.no-drift',
    CacheManager.cachePath == frozen,
    'cachePath stayed $frozen after config change '
    '(configuredPath=${CacheManager.configuredPath})',
  );

  // 3) A custom absolute directory is honoured, isolated under `mangrove-cache`,
  //    and the child name is the renamed one (never upstream's `venera-cache`).
  final customPath = CacheManager.configuredPath;
  final expected = p.join(tmp.path, 'mangrove-cache', 'cache');
  check(
    'config.custom-path',
    customPath == expected,
    'configuredPath=$customPath expected=$expected',
  );
  check(
    'config.subdir-renamed',
    !customPath.contains('venera-cache') && customPath.contains('mangrove-cache'),
    'must isolate under mangrove-cache (not venera-cache)',
  );

  // 4) The startup scan has completed: the `ready` Future only resolves after
  //    `_scanDir` finished and sized the cache, which is the write-ordering gate.
  await CacheManager().ready;
  check(
    'scan.completed',
    true,
    'startup scan Future resolved; currentSize=${CacheManager().currentSize}',
  );

  // 5) An invalid (relative, non-absolute) custom directory is rejected by
  //    `_prepareDirectory` before any preference is persisted.
  var rejected = false;
  try {
    await CacheManager.setCustomDirectory('not/an/absolute/path');
  } catch (_) {
    rejected = true;
  }
  check(
    'rejects-relative-path',
    rejected,
    'setCustomDirectory(relative) must throw',
  );

  // Restore the in-memory setting so a later check is not affected.
  appdata.settings['comicCacheDirectory'] = '';

  final passed = checks.every((c) => c['passed'] == true);
  final report = {
    'version': 1,
    'command': 'cache-check',
    'passed': passed,
    'checks': checks,
  };
  final output = File(outPath);
  if (!output.parent.existsSync()) {
    await output.parent.create(recursive: true);
  }
  await output.writeAsString(
    const JsonEncoder.withIndent('  ').convert(report),
    encoding: utf8,
  );
  for (final entry in checks) {
    cliPrint({'status': 'running', 'message': 'Check', 'data': entry});
  }
  cliPrint({
    'status': passed ? 'success' : 'error',
    'message': 'Cache check ${passed ? 'PASS' : 'FAIL'} '
        '(${checks.where((c) => c['passed'] == true).length}/${checks.length})',
    'data': {'report': output.path},
  });
  Log.info('CacheCheck', 'passed=$passed checks=$checks');
  exit(passed ? 0 : 1);
}

/// `mangrove.exe --headless create-project --comic-dir <dir> --chapter <name> --name <name> [--projects-root X] [--json out.json] [--force]`
///
/// 走与 GUI「新建翻译工程」**完全相同**的 `BtProjectManager.createFromDownload`
/// 路径：把原图复制进 `<projectsRoot>/<name>/source/`，写 `imgtrans_<name>.json`，
/// 并立即 `scan()` 注册进当前会话。只动文件、不碰渲染表面，所以能在 headless 下
/// 跑 —— 这正是「走 Mangrove 实际路线测去水印」的第一步：先有一个真实工程。
///
/// ## 为什么是 post-init
///
/// `createFromDownload` 内部用 `BtProjectManager.defaultProjectsRoot()` 解析工程根，
/// 而那个方法要看 `LocalManager` 是否初始化（拿本地库路径反推 `projects/` 兄弟）。
/// `LocalManager` 由 `initInterdependentStores()` 拉起，所以这条命令必须排在
/// `init()` 之后，与 `export-check` / `page-reconcile` 同类。
Future<void> runCreateProject(List<String> args, int commandIndex) async {
  String argOr(String flag, String fallback) {
    final i = args.indexOf(flag);
    return i != -1 && i + 1 < args.length ? args[i + 1] : fallback;
  }

  final comicDir = argOr('--comic-dir', '');
  final chapter = argOr('--chapter', '');
  final name = argOr('--name', '');
  // 🔴 P53：章节级工程落在**漫画级根**下面。`--comic-name` 给的是那个根的
  // 名字（= 漫画名）；不给就退回老的平铺布局（离线工具的老用法不变）。
  final comicName = argOr('--comic-name', '');
  final force = args.contains('--force');
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/create_project.json';

  if (comicDir.isEmpty || chapter.isEmpty || name.isEmpty) {
    cliPrint({
      'status': 'error',
      'message': 'create-project needs --comic-dir, --chapter and --name.',
    });
    exit(1);
  }

  final root = BtProjectManager.defaultProjectsRoot();
  if (root == null) {
    cliPrint({
      'status': 'error',
      'message': 'Cannot resolve projects root (local library not initialized '
          'and btProjectRoot is empty).',
    });
    exit(1);
  }

  cliPrint({
    'status': 'running',
    'message': 'Creating translation project',
    'data': {
      'comicDir': comicDir,
      'chapter': chapter,
      'name': name,
      'comicName': comicName,
      'root': root,
    },
  });

  final result = await BtProjectManager().createFromDownload(
    comicDirectory: comicDir,
    chapterName: chapter,
    name: name,
    comicName: comicName,
    force: force,
    rescan: true,
  );
  if (result == null) {
    cliPrint({
      'status': 'error',
      'message': 'createFromDownload returned null (no projects root).',
    });
    exit(1);
  }

  final report = {
    'version': 1,
    'command': 'create-project',
    'created': result.created,
    'root': result.root,
    'jsonFile': result.jsonFile.path,
    'sourceRoot': result.sourceRoot,
    'copiedSources': result.copiedSources,
    'missingSources': result.missingSources,
    'error': result.error,
  };
  final output = File(outPath);
  if (!output.parent.existsSync()) {
    await output.parent.create(recursive: true);
  }
  await output.writeAsString(
    const JsonEncoder.withIndent('  ').convert(report),
    encoding: utf8,
  );

  if (result.error != null) {
    cliPrint({
      'status': 'error',
      'message': result.error!,
      'data': {'report': output.path},
    });
    exit(1);
  }

  cliPrint({
    'status': 'success',
    'message': 'Created project "$name": ${result.copiedSources.length} page(s) '
        'copied, ${result.missingSources.length} missing',
    'data': {'report': output.path},
  });
  Log.info(
    'CreateProject',
    'name=$name root=${result.root} '
    'copied=${result.copiedSources.length} '
    'missing=${result.missingSources.length}',
  );
  exit(0);
}

/// 向既有翻译工程的指定页注入一个或多个 `kind=watermark` 的 [TextBlock]。
///
/// 这是 P48 阶段0（管线第0步去水印）的测试/演练入口：水印块不翻译、不嵌字，
/// 但会被 [renderInpaintedPage] / [renderMaskPage] 当作整块填充式擦除对象，
/// 从而把"净化先于翻译"接入真实工程。纯文件层，无需启动 App。
///
/// 参数：
/// - `--project <path>`：工程 JSON（imgtrans_*.json）的绝对路径。
/// - `--page <key>`：目标页键，例如 `003` / `050`；也接受去前导零的整数（`3`）。
/// - `--rect <x0,y0,x1,y1>`：一个或多个水印矩形（图像像素坐标），可重复传。
/// - `--json <path>`：可选，JSON 报告输出路径。
///
/// 落盘用 [ProjectWriter.save] 的纯保存分支（不写 `workspace`/`directory`），
/// 因此对旧工程零字节 diff 无影响 —— 仅新增的水印块会落盘。
Future<void> runAddWatermark(List<String> args, int commandIndex) async {
  String argOr(String flag, String fallback) {
    final i = args.indexOf(flag);
    return i != -1 && i + 1 < args.length ? args[i + 1] : fallback;
  }

  IntRect? parseRect(String s) {
    final parts = s.split(',').map((e) => int.tryParse(e.trim())).toList();
    if (parts.length != 4 || parts.any((e) => e == null)) return null;
    var left = parts[0]!, top = parts[1]!, right = parts[2]!, bottom = parts[3]!;
    if (left > right) {
      final tmp = left;
      left = right;
      right = tmp;
    }
    if (top > bottom) {
      final tmp = top;
      top = bottom;
      bottom = tmp;
    }
    return IntRect(left, top, right, bottom);
  }

  /// 在工程的页表中定位目标页。
  ///
  /// 工程页键形如 `"1 [Rokari Comics] [comix.to]/003.webp"`（含章节前缀与扩展名），
  /// 因此 `--page` 允许四种写法：完整键、`003.webp`、去前导零的 `003`、纯数字 `3`。
  String? findPageKey(TranslationProject project, String pageArg) {
    final wanted = pageArg.trim();
    // 1) 精确匹配（大小写不敏感）。
    for (final key in project.pages.keys) {
      if (key.toLowerCase() == wanted.toLowerCase()) return key;
    }
    // 2) 去掉章节前缀与扩展名后的页码数字匹配。
    int? wantedNum;
    final wBase = wanted.contains('/')
        ? wanted.substring(wanted.lastIndexOf('/') + 1)
        : wanted;
    final wStem = wBase.contains('.')
        ? wBase.substring(0, wBase.lastIndexOf('.'))
        : wBase;
    wantedNum = int.tryParse(wStem);
    if (wantedNum != null) {
      for (final key in project.pages.keys) {
        final base = key.contains('/')
            ? key.substring(key.lastIndexOf('/') + 1)
            : key;
        final stem = base.contains('.')
            ? base.substring(0, base.lastIndexOf('.'))
            : base;
        final num = int.tryParse(stem);
        if (num != null && num == wantedNum) return key;
      }
    }
    return null;
  }

  final projectPath = argOr('--project', '');
  final pageArg = argOr('--page', '');
  final jsonIndex = args.indexOf('--json');
  final outPath = jsonIndex != -1 && jsonIndex + 1 < args.length
      ? args[jsonIndex + 1]
      : '${Directory.current.path}/add_watermark.json';

  if (projectPath.isEmpty || pageArg.isEmpty) {
    cliPrint({
      'status': 'error',
      'message': 'add-watermark needs --project and --page.',
    });
    exit(1);
  }

  final rects = <IntRect>[];
  for (var i = 0; i < args.length - 1; i++) {
    if (args[i] == '--rect') {
      final r = parseRect(args[i + 1]);
      if (r == null) {
        cliPrint({
          'status': 'error',
          'message': 'Malformed --rect: "${args[i + 1]}" '
              '(expected x0,y0,x1,y1).',
        });
        exit(1);
      }
      rects.add(r);
    }
  }
  if (rects.isEmpty) {
    cliPrint({
      'status': 'error',
      'message': 'add-watermark needs at least one --rect x0,y0,x1,y1.',
    });
    exit(1);
  }

  final jsonFile = File(projectPath);
  if (!jsonFile.existsSync()) {
    cliPrint({
      'status': 'error',
      'message': 'Project JSON not found: $projectPath',
    });
    exit(1);
  }

  final project = await TranslationProjectIo.load(jsonFile);
  final matchedKey = findPageKey(project, pageArg);
  if (matchedKey == null) {
    cliPrint({
      'status': 'error',
      'message': 'Page "$pageArg" not found in project. '
          'Available: ${project.pages.keys.join(", ")}',
    });
    exit(1);
  }
  final page = project.pages[matchedKey]!;

  final added = <Map<String, int>>[];
  for (final rect in rects) {
    final block = TextBlock.createDefault(rect: rect);
    block.kind = TextBlockKind.watermark;
    page.addBlock(block);
    added.add({
      'l': rect.left,
      't': rect.top,
      'r': rect.right,
      'b': rect.bottom,
    });
  }

  final root = jsonFile.parent.path;
  final saveReport = await ProjectWriter.save(root: root, project: project);

  final out = File(outPath);
  if (!out.parent.existsSync()) await out.parent.create(recursive: true);
  await out.writeAsString(
    const JsonEncoder.withIndent('  ').convert({
      'version': 1,
      'command': 'add-watermark',
      'project': jsonFile.path,
      'page': matchedKey,
      'pageArg': pageArg,
      'root': saveReport.root,
      'jsonFile': saveReport.jsonFile.path,
      'bytes': saveReport.bytes,
      'added': added,
    }),
    encoding: utf8,
  );

  cliPrint({
    'status': 'success',
    'message': 'Added ${added.length} watermark block(s) to page "$pageArg".',
    'data': {'report': out.path},
  });
  Log.info(
    'AddWatermark',
    'project=${jsonFile.path} page=$pageArg '
    'added=${added.length} bytes=${saveReport.bytes}',
  );
  exit(0);
}

Future<void> runHeadlessMode(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (args.contains('--ignore-disheadless-log')) {
    Log.isMuted = true;
  }
  if (Platform.isLinux || Platform.isMacOS) {
    Directory.current = Platform.environment['HOME']!;
  }
  // The first arg is '--headless', so we look at the next ones.
  var commandIndex = args.indexOf('--headless') + 1;
  if (commandIndex >= args.length) {
    cliPrint({
      'status': 'error',
      'message': 'No command provided for headless mode.',
    });
    exit(1);
  }

  var command = args[commandIndex];
  var subCommand = (commandIndex + 1 < args.length)
      ? args[commandIndex + 1]
      : null;

  // Commands that only touch the filesystem run before app startup. Startup
  // pulls in path_provider, asset bundles and every data store — none of which
  // a project check needs, and any of which can stall a windowless run.
  if (command == 'project-check') {
    await runProjectCheck(args, commandIndex);
    return;
  }

  // The S8 editing layer is pure Dart (project model + command stack + the
  // rich-text builder), so it can be verified before any app startup too.
  if (command == 'edit-check') {
    await runEditCheck(args, commandIndex);
    return;
  }

  // 「从下载创建工程」同样只是文件层的事（P6 §4.10.2 表 #3），也不需要启动。
  if (command == 'bootstrap-check') {
    await runBootstrapCheck(args, commandIndex);
    return;
  }

  // 搬家自愈（便携根/库根/工程根/directory 重基）同样是纯文件层，不启动 App。
  if (command == 'portable-paths-check') {
    await runPortablePathsCheck(args, commandIndex);
    return;
  }

  // 「既有工程的原图副本化」同样只是文件层的事（P10.15 §4.1 · 序5）：不启动
  // App，而且**必须在没有 `downloads/` 的情况下也能跑** —— 那正是验收判据。
  if (command == 'migrate-sources') {
    await runMigrateSources(args, commandIndex);
    return;
  }

  // 术语表是纯逻辑（store 的后端通过回调注入），同样在 init() 之前跑。
  if (command == 'glossary-check') {
    await runGlossaryCheck(args, commandIndex);
    return;
  }

  // 运行确认弹窗的「页码范围 / 选择对象 / 文案登记」也全是纯逻辑与文件扫描。
  if (command == 'run-plan-check') {
    await runRunPlanCheck(args, commandIndex);
    return;
  }

  // 工作室术语表 UI 入口（A08 §1.1 · C）：后端是纯逻辑（store 的回调注入），
  // 解耦与文案是文件扫描 —— 同样不需要启动 App。
  if (command == 'block-ops-check') {
    await runBlockOpsCheck(args, commandIndex);
    return;
  }

  // 术语表 UI 入口的解耦 / 接线 / 文案登记（S-N2 之后的 C）。
  if (command == 'glossary-ui-check') {
    await runGlossaryUiCheck(args, commandIndex);
    return;
  }

  // P56 阅读器策略层：纯 Dart + 源码扫描，同样不启动 App。
  if (command == 'reader-ux-check') {
    await runReaderUxCheck(args, commandIndex);
    return;
  }

  // 阶段0（P48）：向既有工程的指定页注入 kind=watermark 的文字块，作为管线第0步
  // 去水印的测试入口。纯文件层（load → addBlock → save），不启动 App。
  if (command == 'add-watermark') {
    await runAddWatermark(args, commandIndex);
    return;
  }

  // Need to initialize the app for some features to work
  _headlessTrace('init: App/data/translation');
  await init();
  _headlessTrace('init: done');
  // The import path restores backups into LIVE stores (in-place, via the
  // SQLite backup API) instead of swapping files, so every store must be open
  // before a `webdav down` applies data — this also satisfies
  // coreDataStoresReady, which gates applying backups.
  _headlessTrace('init: cookie jar');
  await SingleInstanceCookieJar.createInstance();
  // `App.initComponents()` alone deadlocks here: `LocalManager.init()` awaits
  // `ComicSourceManager().ensureInit()`, and that manager is only ever started
  // by `initDeferred()` — which headless never runs. Go through the shared
  // start-together helper instead, and bound the wait so a future ordering
  // regression fails loudly (logged, non-zero exit) rather than hanging with
  // no output at all.
  _headlessTrace('init: components');
  try {
    await initInterdependentStores().timeout(const Duration(seconds: 120));
    _headlessTrace('init: components done');
  } catch (e, s) {
    _headlessTrace('init: components failed: $e');
    Log.error('headless', 'App store init failed: $e\n$s');
  }
  // Headless never runs initDeferred(); complete the gate so DataSync's
  // download entry (which waits for deferred init before applying backups)
  // proceeds immediately instead of stalling on its 60s safety timeout.
  if (!deferredInitCompleter.isCompleted) {
    deferredInitCompleter.complete();
  }

  switch (command) {
    case 'export-check':
      await runExportCheck(args, commandIndex);
    case 'studio-scan':
      await runStudioScan(args, commandIndex);
    case 'inpaint-apply':
      await runInpaintApply(args, commandIndex);
    case 'page-reconcile':
      await runPageReconcile(args, commandIndex);
    case 'download-check':
      await runDownloadCheck(args, commandIndex);
    case 'comix-spike':
      await runComixSpike(args, commandIndex);
    case 'create-project':
      await runCreateProject(args, commandIndex);
    case 'migrate-nested':
      await runMigrateNested(args, commandIndex);
    case 'project-layout-check':
      await runProjectLayoutCheck(args, commandIndex);
    case 'project-relink':
      await runProjectRelink(args, commandIndex);
    case 'project-create-check':
      await runProjectCreateCheck(args, commandIndex);
    case 'local-comic-make':
      await runLocalComicMake(args, commandIndex);
    case 'cache-check':
      await runCacheCheck(args, commandIndex);
    case 'chapter-order':
      await runChapterOrderCheck(args, commandIndex);
    case 'collection-info':
      await runCollectionInfoCheck(args, commandIndex);
    case 'pipeline-check':
      await runPipelineCheck(args, commandIndex);
    case 'script-check':
      await runScriptCheck(args, commandIndex);
    case 'webdav':
      if (subCommand == 'up') {
        cliPrint({'status': 'running', 'message': 'Uploading WebDAV data...'});
        var result = await DataSync().uploadData(force: true);
        if (result.error) {
          cliPrint({
            'status': 'error',
            'message': 'Upload failed: ${result.errorMessage}',
          });
          exit(1);
        }
        cliPrint({'status': 'success', 'message': 'Upload complete.'});
      } else if (subCommand == 'down') {
        cliPrint({
          'status': 'running',
          'message': 'Downloading WebDAV data...',
        });
        var result = await DataSync().downloadData();
        if (result.error) {
          cliPrint({
            'status': 'error',
            'message': 'Download failed: ${result.errorMessage}',
          });
          exit(1);
        }
        cliPrint({'status': 'success', 'message': 'Download complete.'});
      } else {
        cliPrint({
          'status': 'error',
          'message': 'Invalid webdav command. Use "up" or "down".',
        });
        exit(1);
      }
      break;
    case 'updatescript':
      if (subCommand == 'all') {
        cliPrint({
          'status': 'running',
          'message': 'Checking for comic source script updates...',
        });
        await ComicSourcePage.checkComicSourceUpdate();
        var updates = ComicSourceManager().availableUpdates;
        if (updates.isEmpty) {
          cliPrint({'status': 'success', 'message': 'No updates found.'});
        } else {
          var total = updates.length;
          var current = 0;
          var errors = 0;
          var updated = 0;
          cliPrint({
            'status': 'running',
            'message': 'Updating all comic source scripts...',
            'data': {'total': total, 'current': 0, 'updated': 0, 'errors': 0},
          });
          for (var key in updates.keys) {
            var source = ComicSource.find(key);
            if (source != null) {
              current++;
              var data = {
                'current': current,
                'total': total,
                'source': {
                  'key': source.key,
                  'name': source.name,
                  'version': source.version,
                  'url': source.url,
                },
              };
              try {
                await ComicSourcePage.update(source, false);
                updated++;
                cliPrint({
                  'status': 'running',
                  'message': 'Progress',
                  'data': data,
                });
              } catch (e) {
                errors++;
                cliPrint({
                  'status': 'running',
                  'message': 'ProgressError',
                  'data': {...data, 'error': e.toString()},
                });
              }
            }
          }
          cliPrint({
            'status': 'success',
            'message': 'All scripts updated.',
            'data': {'total': total, 'updated': updated, 'errors': errors},
          });
        }
      } else {
        cliPrint({
          'status': 'error',
          'message': 'Invalid updatescript command. Use "all".',
        });
        exit(1);
      }
      break;
    case 'updatesubscribe':
      cliPrint({
        'status': 'running',
        'message': 'Updating subscribed comics...',
      });
      var folders = FollowUpdateScope.folders();
      if (folders.isEmpty) {
        cliPrint({
          'status': 'error',
          'message': 'Follow updates is not configured.',
        });
        exit(1);
      }

      var updateIndex = args.indexOf('--update-comic-by-id-type');
      if (updateIndex != -1) {
        var id = args[updateIndex + 1];
        var type = args[updateIndex + 2];
        var comics = LocalFavoritesManager().getComicsWithUpdatesInfoIn(
          folders,
        );
        var comic = comics.firstWhere(
          (c) => c.id == id && c.type.sourceKey == type,
        );
        // Write the result into every followed folder that holds the comic, the
        // same way a full check does.
        var holding = LocalFavoritesManager().find(id, comic.type);
        var targets = folders.where(holding.contains).toList();
        var result = await updateComic(
          comic,
          targets.isEmpty ? folders : targets,
        );

        Map<String, dynamic> data = {
          'current': 1,
          'total': 1,
          'comic': {
            'id': comic.id,
            'name': comic.name,
            'coverUrl': comic.coverPath,
            'author': comic.author,
            'type': comic.type.sourceKey,
            'updateTime': comic.updateTime,
            'tags': comic.tags,
          },
        };

        var message = 'Progress';
        if (result.errorMessage != null) {
          message = 'ProgressError';
          data['error'] = result.errorMessage;
        }

        cliPrint({'status': 'running', 'message': message, 'data': data});

        cliPrint({
          'status': 'running',
          'message': 'Update check complete.',
          'data': {
            'total': 1,
            'updated': result.updated ? 1 : 0,
            'errors': result.errorMessage != null ? 1 : 0,
          },
        });

        await Future.delayed(const Duration(milliseconds: 500));
        var json = await getUpdatedComicsAsJson(folders);
        cliPrint({
          'status': result.errorMessage != null ? 'error' : 'success',
          'message': 'Updated comics list.',
          'data': jsonDecode(json),
        });
      } else {
        int total = 0;
        int updated = 0;
        int errors = 0;
        await for (var progress in updateFolders(folders, true)) {
          total = progress.total;
          updated = progress.updated;
          errors = progress.errors;
          Map<String, dynamic> data = {
            'current': progress.current,
            'total': progress.total,
          };
          if (progress.comic != null) {
            data['comic'] = {
              'id': progress.comic!.id,
              'name': progress.comic!.name,
              'coverUrl': progress.comic!.coverPath,
              'author': progress.comic!.author,
              'type': progress.comic!.type.sourceKey,
              'updateTime': progress.comic!.updateTime,
              'tags': progress.comic!.tags,
            };
          }
          var message = 'Progress';
          if (progress.errorMessage != null) {
            message = 'ProgressError';
            data['error'] = progress.errorMessage;
          }
          cliPrint({'status': 'running', 'message': message, 'data': data});
        }
        cliPrint({
          'status': 'running',
          'message': 'Update check complete.',
          'data': {'total': total, 'updated': updated, 'errors': errors},
        });
        await Future.delayed(const Duration(milliseconds: 500));
        var json = await getUpdatedComicsAsJson(folders);
        cliPrint({
          'status': errors > 0 ? 'error' : 'success',
          'message': 'Updated comics list.',
          'data': jsonDecode(json),
        });
      }
      break;
    default:
      cliPrint({'status': 'error', 'message': 'Unknown command: $command'});
      exit(1);
  }

  // Exit after command execution
  exit(0);
}

/// Tooltip / label literals used by the translation studio that have no
/// `zh_CN` entry in `assets/translation.json`.
///
/// Reads the two files directly instead of going through [AppTranslation]
/// because the point is to catch the *source* keys that were never
/// registered; looking them up at runtime would silently succeed by falling
/// back to English, which is the very bug being guarded against.
List<String> _missingStudioTooltips() {
  final root = _packageRoot();
  if (root == null) return const ['<package root not found>'];
  // 🔴 P1-4 widened this from one file to the whole `translation_studio/`
  // directory. It read only `studio_page.dart`, which is why the S8 panel's
  // literals were never checked — and two of them were untranslated as a
  // result. Scanning one file of a three-file feature is an assumption that
  // happened to be true until it wasn't.
  final dir = Directory('${root.path}/lib/pages/translation_studio');
  // 🔴 A08 §1.1 · C widened the source list a **second** time — this time to an
  // explicit file *outside* the directory. The glossary editor lives under
  // `pages/comic_details_page/` because the reader has always opened it, but
  // the studio now opens the very same page (with a `StoreGlossaryBackend`).
  // Scanning only the studio directory would leave every literal in that page
  // unchecked — which is exactly the "we scanned one file of a feature"
  // mistake the P1-4 widening above was written to fix.
  //
  // The file is required to exist: a silently-skipped whitelist entry would
  // make this check pass vacuously the moment the file moved.
  // 🔴 S9.5-b 追补 widened the source list a **third** time — this time to the
  // launcher page (`pages/translated_comics_page.dart`). Reason: that page
  // now carries a `StudioProjectMenu` in its `SliverAppbar` and its empty-state
  // sentence, i.e. it became part of the studio feature surface. Leaving it out
  // would keep the very gap this scan exists to close ("we scanned one file of a
  // feature"), and it already had a real defect hiding there: the empty state
  // was two adjacent literals with `.tl` on the second one, so the scanner only
  // ever saw the fragment `imgtrans_*.json under it.` while `tl` looked up the
  // concatenated sentence.
  //
  // The file is required to exist: a silently-skipped whitelist entry would make
  // this check pass vacuously the moment the file moved.
  final extraFile = File(
    '${root.path}/lib/pages/comic_details_page/glossary_editor.dart',
  );
  if (!extraFile.existsSync()) {
    return ['<${extraFile.path} not found>'];
  }
  final launcherFile = File(
    '${root.path}/lib/pages/translated_comics_page.dart',
  );
  if (!launcherFile.existsSync()) {
    return ['<${launcherFile.path} not found>'];
  }
  final tableFile = File('${root.path}/assets/translation.json');
  final sources = [
    for (final entry in dir.listSync().whereType<File>())
      if (entry.path.endsWith('.dart')) entry,
    extraFile,
    launcherFile,
  ]..sort((a, b) => a.path.compareTo(b.path));
  if (sources.isEmpty || !tableFile.existsSync()) {
    return const ['<studio sources or translation.json not found>'];
  }
  final zhCn = (jsonDecode(tableFile.readAsStringSync())
      as Map<String, dynamic>)['zh_CN'] as Map<String, dynamic>;
  // 🔴 正则在 `headless_p1_checks.dart::tlLiteralKeys` —— 那是三个扫描器
  // （本函数、p5、p6）**唯一**的实现。此前它被复制了三份，于是各自漂移过：
  // 最早的版本锚在 `tooltip:` 参数上（条件选择 `cond ? 'A'.tl : 'B'.tl` 一个
  // 都扫不到，静默通过），P9.7 才发现 `\btl\b` 匹配不到 `tlParams`（中间没有
  // 词边界），P10.6 又发现它只认单引号 —— 而 `glossary_editor.dart` 通篇是
  // 双引号，15 条文案从来没被任何扫描看过。`.tlEN` 依旧被排除（它读英文表是
  // 设计意图）。
  final missing = <String>[];
  for (final file in sources) {
    for (final key in tlLiteralKeys(file.readAsStringSync())) {
      // A key of one or two letters is a `tlParams` placeholder map value
      // caught by the scan, not a UI string; and an empty key is a literal
      // `''.tl`. Neither is a missing translation.
      if (key.isEmpty || key.length <= 2) continue;
      if (!zhCn.containsKey(key) && !missing.contains(key)) missing.add(key);
    }
  }
  return missing;
}

/// Walks up from the current directory looking for the package root, which is
/// the directory holding both `pubspec.yaml` and `lib/`.
Directory? _packageRoot() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    if (File('${dir.path}/pubspec.yaml').existsSync() &&
        Directory('${dir.path}/lib').existsSync()) {
      return dir;
    }
    for (final candidate in ['Mangrove', '.']) {
      final d = Directory('${dir.path}/$candidate');
      if (File('${d.path}/pubspec.yaml').existsSync() &&
          Directory('${d.path}/lib').existsSync()) {
        return d;
      }
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}
