import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/account_switcher.dart';
import '../services/store.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_background.dart';
import '../widgets/app_card.dart';
import 'login_page.dart';

/// 切换账号：已登录的账号留在系统安全存储里，点一下就能切回去。
class AccountsPage extends StatefulWidget {
  const AccountsPage({super.key});

  @override
  State<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends State<AccountsPage> {
  late Future<List<SavedAccount>> _accounts;
  String? _currentUid;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _currentUid = context.read<AppStore>().currentUser?.id;
    _accounts = _reload();
  }

  /// 进页面就把当前账号记下来，切走之后才回得来。
  Future<List<SavedAccount>> _reload() async {
    await AccountSwitcher.rememberCurrent(context.read<AppStore>().currentUser);
    return AccountSwitcher.load();
  }

  Future<void> _addAccount() async {
    // 先把当前账号连 session 和源快照存进钥匙串，之后才能一键切回/迁移
    await AccountSwitcher.rememberCurrent(context.read<AppStore>().currentUser);
    await _snapshotCurrentSources();
    if (!mounted) return;
    // 直接开登录页；新账号登录成功会用新 session 覆盖旧的，不用先退出
    final added = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
    if (!mounted || added != true) return;
    // 此刻 auth 层已经是新账号，但 profile 还在异步拉、store 里可能还是旧资料。
    // 所以只读列表，并按 auth user 标记当前账号，别拿旧 uid 拼新 session 写回去。
    setState(() {
      _currentUid = SupabaseService.user?.id;
      _accounts = AccountSwitcher.load();
    });
  }

  Future<void> _switchTo(SavedAccount account) async {
    if (account.uid == _currentUid || _busy) return;
    setState(() => _busy = true);
    // 切走前把当前账号的源抓一份快照，供之后一键迁移
    await _snapshotCurrentSources();
    final ok = await AccountSwitcher.switchTo(account);
    if (!mounted) return;
    if (!ok) {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L.of(context)!.switchAccountFailed)),
      );
      return;
    }
    // auth 状态变化由 AuthGate 接住：重新拉 profile，再合并云端数据
    Navigator.popUntil(context, (route) => route.isFirst);
  }

  Future<void> _remove(SavedAccount account) async {
    await AccountSwitcher.forget(account.uid);
    if (!mounted) return;
    setState(() => _accounts = _reload());
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(L.of(context)!.accountRemoved)));
  }

  /// 把另一个账号的源快照导入到当前账号（不用导出 JSON 来回切）
  /// 切走前把当前账号的源存成快照
  Future<void> _snapshotCurrentSources() async {
    final uid = _currentUid;
    if (uid == null || uid.isEmpty) return;
    final sources = context.read<AppStore>().exportSources();
    await AccountSwitcher.saveSourcesSnapshot(uid, [sources]);
  }

  Future<void> _importSources(SavedAccount account) async {
    if (_busy) return;
    setState(() => _busy = true);
    final t = L.of(context)!;
    final snapshot = await AccountSwitcher.loadSourcesSnapshot(account.uid);
    if (snapshot.isEmpty) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(t.importSourcesEmpty)));
      }
      return;
    }
    final store = context.read<AppStore>();
    final added = await store.importSources(snapshot.join('\n'));
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t.importSourcesFrom(account.displayName, added))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context)!;
    return AppBackground(
      child: Scaffold(
        appBar: AppBar(title: Text(t.switchAccount)),
        body: FutureBuilder<List<SavedAccount>>(
          future: _accounts,
          builder: (context, snapshot) {
            final list = snapshot.data ?? const <SavedAccount>[];
            return ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                8,
                20,
                40 + MediaQuery.viewPaddingOf(context).bottom,
              ),
              children: [
                Text(
                  t.switchAccountHint,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.7,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: Text(
                        t.switchAccountEmpty,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ),
                  )
                else
                  for (final account in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AppCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        onTap: account.uid == _currentUid || _busy
                            ? null
                            : () => _switchTo(account),
                        child: Row(
                          children: [
                            _Avatar(account: account),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    account.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    account.uid == _currentUid
                                        ? t.currentAccount
                                        : account.email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textTertiary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (account.uid != _currentUid) ...[
                              IconButton(
                                tooltip: t.importSourcesFromAccount,
                                onPressed: _busy
                                    ? null
                                    : () => _importSources(account),
                                icon: Icon(
                                  Icons.input_rounded,
                                  size: 18,
                                  color: AppColors.primary,
                                ),
                              ),
                              IconButton(
                                onPressed: _busy
                                    ? null
                                    : () => _remove(account),
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: AppColors.textTertiary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 46,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _addAccount,
                    icon: Icon(
                      Icons.person_add_outlined,
                      size: 17,
                      color: AppColors.primary,
                    ),
                    label: Text(
                      t.addAccount,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AppColors.primary,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: AppColors.primary.withValues(alpha: 0.35),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.account});

  final SavedAccount account;

  @override
  Widget build(BuildContext context) {
    final color = Color(account.colorValue ?? 0xFF4C8DFF);
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(
        account.displayName.characters.first.toUpperCase(),
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }
}
