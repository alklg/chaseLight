import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/user_account.dart';
import '../services/store.dart';
import '../theme/app_theme.dart';

/// 统一的用户头像：有图显示图，没图退回色块 + 首字。
///
/// 用 bytes 而不是 Image.file：头像文件名固定，按路径缓存会一直显示旧图。
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.user,
    required this.store,
    this.size = 32,
  });

  final UserAccount? user;
  final AppStore store;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = user?.color ?? AppColors.primary;
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(
        user?.initial ?? '·',
        style: TextStyle(
          fontSize: size * 0.4,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );

    final name = user?.avatarName;
    if (name == null || name.isEmpty) return fallback;

    return FutureBuilder<Uint8List?>(
      future: store.imageBytes(name),
      builder: (context, snap) {
        final bytes = snap.data;
        if (bytes == null || bytes.isEmpty) return fallback;
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: AppColors.surface.withValues(alpha: 0.9),
              width: 1.2,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.memory(
            bytes,
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => fallback,
          ),
        );
      },
    );
  }
}
