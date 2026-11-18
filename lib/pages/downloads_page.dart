import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/app_localizations.dart';
import '../models/media_source.dart';
import '../services/downloads.dart';
import '../services/store.dart';
import '../theme/app_theme.dart';
import '../widgets/app_background.dart';
import 'detail_page.dart';

/// 下载列表：离线任务都在这里，重启后仍能看到进度。
class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = L.of(context)!;
    final m = DownloadManager.instance;

    return AppBackground(
      child: Scaffold(
        appBar: AppBar(title: Text(t.downloads)),
        body: ListenableBuilder(
          listenable: m,
          builder: (context, _) {
            final tasks = m.tasks;
            if (tasks.isEmpty) {
              return Center(
                child: Text(
                  t.downloadEmpty,
                  style: TextStyle(fontSize: 13, color: AppColors.textTertiary),
                ),
              );
            }
            return ListView.separated(
              padding: EdgeInsets.fromLTRB(
                20,
                8,
                20,
                24 + MediaQuery.viewPaddingOf(context).bottom,
              ),
              itemCount: tasks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final task = tasks[i];
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: kCardGradient,
                    borderRadius: kCardRadius,
                    border: kSoftBorder,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              task.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          if (task.status == DlStatus.failed)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => m.retry(task.key),
                              icon: Icon(
                                Icons.refresh_rounded,
                                size: 19,
                                color: AppColors.primary,
                              ),
                            ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => m.remove(task.key),
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 19,
                              color: AppColors.textTertiary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _statusText(t, task),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: task.status == DlStatus.failed
                              ? AppColors.danger
                              : AppColors.textTertiary,
                        ),
                      ),
                      if (task.status == DlStatus.running ||
                          task.status == DlStatus.queued) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: task.status == DlStatus.queued
                                ? null
                                : task.progress,
                            minHeight: 3,
                            backgroundColor: AppColors.divider,
                          ),
                        ),
                      ],
                      if (task.status == DlStatus.done &&
                          task.path != null) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            if (task.mediaUrl == null)
                              GestureDetector(
                                onTap: () => _open(context, task),
                                behavior: HitTestBehavior.opaque,
                                child: Text(
                                  t.continueRead,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            if (task.mediaUrl == null)
                              const SizedBox(width: 18),
                            GestureDetector(
                              onTap: () => SharePlus.instance.share(
                                ShareParams(
                                  files: [XFile(task.path!)],
                                  text: task.title,
                                ),
                              ),
                              behavior: HitTestBehavior.opaque,
                              child: Text(
                                t.downloadExport,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  /// 打开已下载的书。目录来自下载时落盘的 DetailCache，没网也能进。
  void _open(BuildContext context, DownloadTask task) {
    final t = L.of(context)!;
    MediaSource? found;
    for (final s in context.read<AppStore>().sources) {
      if (s.id == task.sourceId) {
        found = s;
        break;
      }
    }
    final source = found;
    if (source == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t.sourceDeletedBook)));
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DetailPage(
          source: source,
          pageUrl: task.pageUrl,
          fallbackTitle: task.title,
          fallbackCover: task.cover,
        ),
      ),
    );
  }

  String _statusText(L t, DownloadTask task) {
    switch (task.status) {
      case DlStatus.queued:
        return t.dlQueued;
      case DlStatus.running:
        if (task.mediaUrl != null) {
          return task.total > 0
              ? '${t.downloads} ${(task.progress * 100).round()}%'
              : t.dlPreparing;
        }
        return task.total > 0
            ? t.dlRunning(task.done, task.total)
            : t.dlPreparing;
      case DlStatus.done:
        return task.mediaUrl != null ? t.dlDone(1) : t.dlDone(task.done);
      case DlStatus.failed:
        return '${t.dlFailed}${task.error == null ? '' : '：${task.error}'}';
    }
  }
}
