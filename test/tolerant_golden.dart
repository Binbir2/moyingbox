import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// 带像素容差的 golden 比较器
/// 用于容忍字体渲染/阴影抗锯齿的微小非确定性差异（约 3%）
class TolerantComparator implements GoldenFileComparator {
  TolerantComparator(this._base, {required this.tolerance});

  final LocalFileComparator _base;
  final double tolerance;

  @override
  Uri getTestUri(Uri key, int? version) => _base.getTestUri(key, version);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      // ignore: invalid_use_of_protected_member
      await _base.getGoldenBytes(golden),
    );
    if (result.passed) return true;
    return result.diffPercent <= tolerance;
  }

  @override
  Future<void> update(Uri golden, Uint8List imageBytes) => _base.update(golden, imageBytes);
}

/// 在测试 main() 开头调用，替换默认 golden 比较器
void useTolerantGoldenComparator({double tolerance = 0.05}) {
  final base = goldenFileComparator as LocalFileComparator;
  goldenFileComparator = TolerantComparator(base, tolerance: tolerance);
}
