import 'package:flutter/material.dart';

/// 阅读器背景：纯色和渐变共用一个模型。
class ReaderBg {
  const ReaderBg({
    required this.id,
    required this.name,
    required this.nameEn,
    required this.colors,
    required this.text,
    required this.dim,
    required this.accent,
    this.begin = Alignment.topCenter,
    this.end = Alignment.bottomCenter,
  });

  final String id;
  final String name;
  final String nameEn;

  /// 只有一个就是纯色，多个就是渐变
  final List<Color> colors;
  final Color text;
  final Color dim;
  final Color accent;
  final Alignment begin;
  final Alignment end;

  Color get bg => colors.first;
  bool get isSolid => colors.length == 1;

  Decoration get decoration => isSolid
      ? BoxDecoration(color: colors.first)
      : BoxDecoration(
          gradient: LinearGradient(begin: begin, end: end, colors: colors),
        );
}

const kReaderBgs = <ReaderBg>[
  ReaderBg(
    id: 'night',
    name: '墨夜',
    nameEn: 'Night',
    colors: [Color(0xFF121216)],
    text: Color(0xFFCCCCD4),
    dim: Color(0xFF6A6A76),
    accent: Color(0xFF6FA6FF),
  ),
  ReaderBg(
    id: 'paper',
    name: '米黄',
    nameEn: 'Paper',
    colors: [Color(0xFFEDE3CE)],
    text: Color(0xFF3B3226),
    dim: Color(0xFF8B7E68),
    accent: Color(0xFF2A5599),
  ),
  ReaderBg(
    id: 'day',
    name: '素白',
    nameEn: 'Day',
    colors: [Color(0xFFF7F5F0)],
    text: Color(0xFF26262B),
    dim: Color(0xFF94949C),
    accent: Color(0xFF1D5AD9),
  ),
  ReaderBg(
    id: 'black',
    name: '纯黑',
    nameEn: 'Black',
    colors: [Color(0xFF000000)],
    text: Color(0xFFA9A9B2),
    dim: Color(0xFF5A5A64),
    accent: Color(0xFF6FA6FF),
  ),
  ReaderBg(
    id: 'ink',
    name: '水墨',
    nameEn: 'Ink',
    colors: [Color(0xFF14161A), Color(0xFF232830)],
    text: Color(0xFFC9CDD6),
    dim: Color(0xFF6B7280),
    accent: Color(0xFF7FA6E8),
  ),
  ReaderBg(
    id: 'dusk',
    name: '暮色',
    nameEn: 'Dusk',
    colors: [Color(0xFF221B2A), Color(0xFF3A2C33)],
    text: Color(0xFFD6CCD8),
    dim: Color(0xFF7A6E7C),
    accent: Color(0xFFC08BD0),
  ),
  ReaderBg(
    id: 'mist',
    name: '雾蓝',
    nameEn: 'Mist',
    colors: [Color(0xFFE7EEF6), Color(0xFFD3E0EE)],
    text: Color(0xFF2A3340),
    dim: Color(0xFF8A97A6),
    accent: Color(0xFF3B6FA8),
  ),
  ReaderBg(
    id: 'sage',
    name: '豆绿',
    nameEn: 'Sage',
    colors: [Color(0xFFE9EFE3), Color(0xFFD7E2CE)],
    text: Color(0xFF2F3A2C),
    dim: Color(0xFF87957E),
    accent: Color(0xFF5C7A4E),
  ),
  ReaderBg(
    id: 'sand',
    name: '暖沙',
    nameEn: 'Sand',
    colors: [Color(0xFFF3E9D6), Color(0xFFE4D3B7)],
    text: Color(0xFF3D3427),
    dim: Color(0xFF93846C),
    accent: Color(0xFF8A6A3F),
  ),
];

ReaderBg? readerBgById(String? id) {
  for (final b in kReaderBgs) {
    if (b.id == id) return b;
  }
  return null;
}

/// 老版本只存了 theme 序号，迁移用
ReaderBg readerBgForLegacyIndex(int i) => kReaderBgs[i.clamp(0, 3)];
