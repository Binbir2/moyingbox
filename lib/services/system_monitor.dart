import 'dart:io';

/// 轻量系统性能采样（Android /proc 读取，低频调用）
/// CPU 使用率：两次 /proc/stat 采样差值计算（部分安卓系统因沙箱限制无法读取）
/// 内存：/proc/meminfo 的 MemTotal / MemAvailable
class SystemMonitor {
  SystemMonitor._();
  static final SystemMonitor instance = SystemMonitor._();

  List<int>? _prevCpu;

  /// 返回 (cpuPercent, ramUsedPercent, ramUsedMb, ramTotalMb, gpuPercent, tempC)
  /// cpu < 0 / gpu < 0 表示系统限制无法读取；tempC < 0 表示不可用
  Future<({double cpu, double ram, int usedMb, int totalMb, double gpu, double tempC})> sample() async {
    final ram = await _readRam();
    final cpu = await _readCpu();
    final gpu = await _readGpu();
    final tempC = await _readTemp();
    return (
      cpu: cpu,
      ram: ram.$1,
      usedMb: ram.$2,
      totalMb: ram.$3,
      gpu: gpu,
      tempC: tempC,
    );
  }

  /// 读取内存占用
  Future<(double, int, int)> _readRam() async {
    try {
      final f = File('/proc/meminfo');
      if (!f.existsSync()) return (0.0, 0, 0);
      var total = 0, avail = 0;
      for (final line in await f.readAsLines()) {
        if (line.startsWith('MemTotal:')) {
          total = int.tryParse(line.split(RegExp(r'\s+'))[1]) ?? 0;
        } else if (line.startsWith('MemAvailable:')) {
          avail = int.tryParse(line.split(RegExp(r'\s+'))[1]) ?? 0;
        }
      }
      if (total <= 0) return (0.0, 0, 0);
      final usedMb = (total - avail) ~/ 1024;
      final totalMb = total ~/ 1024;
      final pct = (total - avail) / total * 100;
      return (pct.clamp(0, 100).toDouble(), usedMb, totalMb);
    } catch (_) {
      return (0.0, 0, 0);
    }
  }

  /// 读取 CPU 使用率（两次采样差值）
  /// 返回 -1 表示系统限制无法读取（如 /proc 不可读或只允许读一次）
  Future<double> _readCpu() async {
    try {
      final f = File('/proc/stat');
      if (!f.existsSync()) return -1;
      final firstLine = (await f.readAsLines()).firstWhere(
        (l) => l.startsWith('cpu '),
        orElse: () => '',
      );
      if (firstLine.isEmpty) return -1;
      final parts = firstLine
          .split(RegExp(r'\s+'))
          .skip(1)
          .map((e) => int.tryParse(e) ?? 0)
          .toList();
      if (parts.length < 4) return -1;
      final idle = parts[3] + (parts.length > 4 ? parts[4] : 0);
      final total = parts.fold<int>(0, (a, b) => a + b);

      final cur = _prevCpu;
      _prevCpu = [idle, total];
      if (cur == null) return -1; // 首次采样需要两次差值，下次才能给出数值
      final idleDiff = idle - cur[0];
      final totalDiff = total - cur[1];
      if (totalDiff <= 0) return -1;
      return ((totalDiff - idleDiff) / totalDiff * 100).clamp(0, 100);
    } catch (_) {
      return -1;
    }
  }

  /// 读取 GPU 占用率（高通 kgsl 节点；其他 SoC 可能无此节点，返回 -1）
  Future<double> _readGpu() async {
    try {
      final candidates = [
        '/sys/class/kgsl/kgsl-3d0/gpu_busy_percentage',
        '/sys/class/kgsl/kgsl-3d0/gpu_usage',
      ];
      for (final p in candidates) {
        final f = File(p);
        if (f.existsSync()) {
          final v = double.tryParse((await f.readAsString()).trim());
          if (v != null && v >= 0) return v.clamp(0, 100);
        }
      }
      return -1;
    } catch (_) {
      return -1;
    }
  }

  /// 读取设备温度（thermal_zone，毫摄氏度转摄氏度；读不到返回 -1）
  Future<double> _readTemp() async {
    try {
      final dir = Directory('/sys/class/thermal');
      if (!dir.existsSync()) return -1;
      double? best;
      await for (final entity in dir.list()) {
        if (!entity.path.startsWith('/sys/class/thermal/thermal_zone')) continue;
        final t = File('${entity.path}/temp');
        if (!t.existsSync()) continue;
        final raw = int.tryParse((await t.readAsString()).trim());
        if (raw == null || raw <= 0) continue;
        final c = raw / 1000.0;
        if (c > 10 && c < 120) best = best == null ? c : (c > best ? c : best);
      }
      return best ?? -1;
    } catch (_) {
      return -1;
    }
  }
}
