import 'dart:io';
import 'dart:typed_data';

/// GGUF 模型元数据解析结果
class GgufMeta {
  const GgufMeta({
    required this.name,
    required this.architecture,
    required this.parameterCount,
    required this.quant,
    required this.paramsLabel,
  });

  /// 模型名称（general.name 优先）
  final String name;

  /// 架构（general.architecture，如 llama / qwen2）
  final String architecture;

  /// 参数量（由 tensor 维度累加得出）
  final int parameterCount;

  /// 量化标签（general.file_type → Q4_K_M 等；未知返回空串）
  final String quant;

  /// 参数量展示（如 3.1B / 7.6B / 405M）
  final String paramsLabel;

  factory GgufMeta.empty(String fallbackName) => GgufMeta(
        name: fallbackName,
        architecture: '',
        parameterCount: 0,
        quant: '',
        paramsLabel: '',
      );
}

/// GGUF 解析器：只读头部元数据，绝不加载整模型。
/// 解析失败时返回 [GgufMeta.empty]，由调用方降级处理（不崩溃）。
class GgufParser {
  GgufParser._();

  static const _magic = 0x46554747; // "GGUF" LE
}

/// 流式 GGUF 读取器（从文件直接读，内存占用仅头部几 MB）
class GgufReader {
  GgufReader(this._file);

  final File _file;
  late RandomAccessFile _raf;

  static const int _typeUint8 = 0;
  static const int _typeInt8 = 1;
  static const int _typeUint16 = 2;
  static const int _typeInt16 = 3;
  static const int _typeUint32 = 4;
  static const int _typeInt32 = 5;
  static const int _typeFloat32 = 6;
  static const int _typeBool = 7;
  static const int _typeString = 8;
  static const int _typeArray = 9;
  static const int _typeUint64 = 10;
  static const int _typeInt64 = 11;
  static const int _typeFloat64 = 12;

  /// 解析入口
  GgufMeta parse() {
    _raf = _file.openSync();
    try {
      final magic = _u32();
      if (magic != GgufParser._magic) throw Exception('不是 GGUF 文件');
      _u32(); // version
      final tensorCount = _u64();
      final kvCount = _u64();

      String name = '';
      String arch = '';
      int fileType = -1;

      for (var i = 0; i < kvCount; i++) {
        final key = _string();
        final type = _u32();
        final value = _readValue(type);
        if (key == 'general.architecture') {
          arch = value as String? ?? '';
        } else if (key == 'general.name') {
          name = value as String? ?? '';
        } else if (key == 'general.file_type') {
          fileType = value is int ? value : (value is String ? int.tryParse(value) ?? -1 : -1);
        }
      }

      // 参数量：遍历 tensor_info，累加 dims 乘积
      var params = 0;
      for (var i = 0; i < tensorCount; i++) {
        _string(); // tensor name
        final nDims = _u32();
        if (nDims > 8) throw Exception('tensor 维度异常');
        var tensorParams = 1;
        for (var d = 0; d < nDims; d++) {
          final dim = _u64();
          if (dim > 0x400000000) throw Exception('tensor 维度过大');
          tensorParams *= dim;
        }
        _u32(); // ggml type
        _u64(); // offset
        params += tensorParams;
      }

      return GgufMeta(
        name: name.isEmpty ? '' : name,
        architecture: arch,
        parameterCount: params,
        quant: _fileTypeLabel(fileType),
        paramsLabel: _paramsLabel(params),
      );
    } finally {
      _raf.closeSync();
    }
  }

  static String _fileTypeLabel(int t) {
    // GGUF general.file_type 映射（llama.cpp llama_ftype）
    const labels = {
      0: 'F32',
      1: 'F16',
      2: 'Q4_0',
      3: 'Q4_1',
      4: 'Q4_1_F16',
      6: 'Q8_0',
      7: 'Q5_0',
      8: 'Q5_1',
      9: 'Q2_K',
      10: 'Q3_K',
      11: 'Q3_K_S',
      12: 'Q3_K_M',
      13: 'Q3_K_L',
      14: 'Q4_K',
      15: 'Q4_K_S',
      16: 'Q4_K_M',
      17: 'Q5_K',
      18: 'Q5_K_S',
      19: 'Q5_K_M',
      20: 'Q6_K',
      21: 'Q8_0_F16',
      22: 'Q4_0_4_4',
      23: 'Q4_0_4_8',
      24: 'Q4_0_8_8',
      25: 'IQ2_XXS',
      26: 'IQ2_XS',
      27: 'IQ3_XXS',
      28: 'IQ1_S',
      29: 'IQ4_NL',
      30: 'IQ3_S',
      31: 'IQ2_S',
      32: 'IQ4_XS',
      33: 'IQ1_M',
      34: 'BF16',
      35: 'IQ4_K',
    };
    return labels[t] ?? 'Q${t >= 0 ? t : ''}';
  }

  static String _paramsLabel(int n) {
    if (n <= 0) return '';
    if (n >= 1000000000) {
      final b = n / 1000000000;
      return '${b.toStringAsFixed(b >= 10 ? 0 : 1)}B';
    }
    if (n >= 1000000) {
      final m = n / 1000000;
      return '${m.toStringAsFixed(m >= 10 ? 0 : 1)}M';
    }
    return '$n';
  }

  // ---- 底层读取 ----
  Uint8List _bytes(int n) {
    final b = _raf.readSync(n);
    if (b.length != n) throw Exception('GGUF 文件截断');
    return b;
  }

  int _u8() => _bytes(1).first;
  int _i8() => _bytes(1).first.toSigned(8);
  int _u16() => ByteData.sublistView(_bytes(2)).getUint16(0, Endian.little);
  int _i16() => ByteData.sublistView(_bytes(2)).getInt16(0, Endian.little);
  int _u32() => ByteData.sublistView(_bytes(4)).getUint32(0, Endian.little);
  int _i32() => ByteData.sublistView(_bytes(4)).getInt32(0, Endian.little);
  double _f32() => ByteData.sublistView(_bytes(4)).getFloat32(0, Endian.little);
  int _u64() => ByteData.sublistView(_bytes(8)).getUint64(0, Endian.little);
  int _i64() => ByteData.sublistView(_bytes(8)).getInt64(0, Endian.little);
  double _f64() => ByteData.sublistView(_bytes(8)).getFloat64(0, Endian.little);

  String _string() {
    final len = _u64();
    if (len > 4 * 1024 * 1024) throw Exception('GGUF 字符串过长');
    return String.fromCharCodes(_bytes(len));
  }

  dynamic _readValue(int type) {
    switch (type) {
      case _typeUint8:
        return _u8();
      case _typeInt8:
        return _i8();
      case _typeUint16:
        return _u16();
      case _typeInt16:
        return _i16();
      case _typeUint32:
        return _u32();
      case _typeInt32:
        return _i32();
      case _typeFloat32:
        return _f32();
      case _typeBool:
        return _u8() != 0;
      case _typeString:
        return _string();
      case _typeUint64:
        return _u64();
      case _typeInt64:
        return _i64();
      case _typeFloat64:
        return _f64();
      case _typeArray:
        final itemType = _u32();
        final count = _u64();
        if (count > 0x100000) throw Exception('GGUF 数组过长');
        final items = <dynamic>[];
        for (var i = 0; i < count; i++) {
          items.add(_readValue(itemType));
        }
        return items;
      default:
        // 未知类型：跳过 4 字节（类型本身占位），保守结束
        throw Exception('GGUF 未知值类型 $type');
    }
  }
}

/// 便捷入口：解析失败返回空元数据（含回退名）
GgufMeta parseGgufSafe(String path, String fallbackName) {
  try {
    final meta = GgufReader(File(path)).parse();
    final name = meta.name.isNotEmpty ? meta.name : fallbackName;
    return GgufMeta(
      name: name,
      architecture: meta.architecture,
      parameterCount: meta.parameterCount,
      quant: meta.quant,
      paramsLabel: meta.paramsLabel,
    );
  } catch (_) {
    return GgufMeta.empty(fallbackName);
  }
}
