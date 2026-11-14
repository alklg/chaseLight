import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../reader/reader_bgs.dart';
import '../services/store.dart';
import '../theme/app_theme.dart';
import '../widgets/app_background.dart';

/// 阅读器背景：纯色 + 渐变，选中即时生效。
class ReaderBackgroundPage extends StatefulWidget {
  const ReaderBackgroundPage({super.key});

  @override
  State<ReaderBackgroundPage> createState() => _ReaderBackgroundPageState();
}

class _ReaderBackgroundPageState extends State<ReaderBackgroundPage> {
  late String _current;

  @override
  void initState() {
    super.initState();
    final rp = context.read<AppStore>().readerPrefs;
    _current = (rp['bg'] as String?) ?? 'day';
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context)!;
    final isEn = Localizations.localeOf(context).languageCode == 'en';

    return AppBackground(
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(title: Text(t.readerBackground)),
        body: GridView.builder(
          padding: EdgeInsets.fromLTRB(
            20,
            MediaQuery.paddingOf(context).top + kToolbarHeight + 12,
            20,
            24 + MediaQuery.viewPaddingOf(context).bottom,
          ),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 16,
            crossAxisSpacing: 12,
            childAspectRatio: 0.74,
          ),
          itemCount: kReaderBgs.length,
          itemBuilder: (context, i) {
            final bg = kReaderBgs[i];
            final active = bg.id == _current;
            return GestureDetector(
              onTap: () async {
                setState(() => _current = bg.id);
                await context.read<AppStore>().saveReaderPrefs({
                  'bg': bg.id,
                  'theme': i,
                });
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      decoration: BoxDecoration(
                        color: bg.isSolid ? bg.bg : null,
                        gradient: bg.isSolid
                            ? null
                            : LinearGradient(
                                begin: bg.begin,
                                end: bg.end,
                                colors: bg.colors,
                              ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: active
                              ? AppColors.primary
                              : Colors.white.withValues(alpha: 0.25),
                          width: active ? 2.2 : 1,
                        ),
                      ),
                      child: active
                          ? Align(
                              alignment: Alignment.topRight,
                              child: Padding(
                                padding: const EdgeInsets.all(7),
                                child: Icon(
                                  Icons.check_circle_rounded,
                                  size: 18,
                                  color: bg.accent,
                                ),
                              ),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    isEn ? bg.nameEn : bg.name,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: active
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
