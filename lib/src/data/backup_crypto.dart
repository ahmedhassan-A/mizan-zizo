/// طبقة تشفير النسخة الاحتياطية (12.6أ): تحويل بايتات ملف JSON إلى ملف مشفّر قبل المشاركة أو الرفع.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../core/ui_lang.dart';
import 'backup_service.dart' show BackupFormatException;

/// طبقة تشفير النسخة الاحتياطية (12.6أ): تحويل بايتات ملف JSON إلى ملف مشفّر قبل المشاركة أو الرفع.
///
/// التصميم:
/// - اشتقاق مفتاح من عبارة سر مخصّصة للنسخة الاحتياطية عبر Argon2id (OWASP baseline: 19 MiB / t=2 / p=1).
/// - تشفير موثّق XChaCha20-Poly1305: فك التشفير بعبارة سر خاطئة أو بيانات معدّلة **يفشل** ولا يُنتج شيئًا.
/// - ترويسة تحمل نسخة الصيغة ومعاملات KDF والملح والـ nonce. ليست داخل نطاق الـ MAC
///   (التوثيق يغطي النص المشفّر فقط)؛ معاملات KDF فيها تُفحص ضمن حدود قبل الاشتقاق،
///   وتغييرها بلا كشف محصور بتلك الحدود، أما المحتوى نفسه فيبقى موثّقًا بالكامل.
///
/// حدود صادقة:
/// - من ينسى عبارة السر يفقد محتوى الملف: لا استرداد، ولا يوجد مفتاح احتياطي.
/// - الحماية تبدأ من لحظة تشفير الملف؛ ما قبلها بايتات JSON عادية في ذاكرة الجهاز.
/// - التفعيل قرار المالك: هذه الطبقة موجودة خلف البوابة ولا تُستخدم في أي مسار مفعّل بعد.

const List<int> kBackupEncryptedMagic = [0x4D, 0x5A, 0x42, 0x4B]; // 'MZBK'
const int kBackupCryptoVersion = 1;
/// الحد الأدنى لكلمة سر النسخة (الملف المحلي وDrive).
const int kMinBackupPassphraseLength = 8;
const int _kdfArgon2id = 1;

/// حدود قبول معاملات KDF الواردة في ملف: تُفحص **قبل** أي اشتقاق حتى لا يستنزف ملف معادٍ الذاكرة أو الزمن.
const int kMinMemoryKiB = 1024;
const int kMaxMemoryKiB = 65536;
const int kMaxIterations = 8;
const int kMaxParallelism = 4;

const int _saltLen = 16;
const int _nonceLen = 24;
const int _macLen = 16;
const int _headerLen = 4 + 1 + 1 + 4 + 1 + 1 + _saltLen + _nonceLen; // 52

String get _kCorruptMessage => tr('ملف النسخة الاحتياطية غير مدعوم أو معطوب.', 'The backup file is unsupported or corrupt.');
String get _kWrongPassphraseMessage => tr('عبارة السر غير صحيحة أو الملف عُدِّل.', 'Wrong passphrase, or the file was modified.');

/// معاملات Argon2id الموصى بها (OWASP Password Storage Cheat Sheet: 19 MiB / t=2 / p=1).
const int kDefaultMemoryKiB = 19 * 1024;
const int kDefaultIterations = 2;
const int kDefaultParallelism = 1;

class BackupKdfParams {
  const BackupKdfParams({
    this.memoryKiB = kDefaultMemoryKiB,
    this.iterations = kDefaultIterations,
    this.parallelism = kDefaultParallelism,
  });

  final int memoryKiB;
  final int iterations;
  final int parallelism;

  bool get withinAcceptanceBounds =>
      memoryKiB >= kMinMemoryKiB &&
      memoryKiB <= kMaxMemoryKiB &&
      iterations >= 1 &&
      iterations <= kMaxIterations &&
      parallelism >= 1 &&
      parallelism <= kMaxParallelism;

  Argon2id toAlgorithm() => Argon2id(
        memory: memoryKiB,
        parallelism: parallelism,
        iterations: iterations,
        hashLength: 32,
      );

  Future<SecretKey> deriveKey(String passphrase, List<int> salt) => toAlgorithm().deriveKey(
        secretKey: SecretKey(utf8.encode(passphrase)),
        nonce: salt,
      );
}

List<int> _secureRandomBytes(int n) {
  final rng = Random.secure();
  return List<int>.generate(n, (_) => rng.nextInt(256), growable: false);
}

/// هل هذه البايتات ملفًا مشفّرًا بهذه الصيغة؟ (فحص الترويسة فقط؛ لا يفك شيئًا).
bool isEncryptedBackupBytes(List<int> data) {
  if (data.length < kBackupEncryptedMagic.length) return false;
  for (var i = 0; i < kBackupEncryptedMagic.length; i++) {
    if (data[i] != kBackupEncryptedMagic[i]) return false;
  }
  return true;
}

class _ParsedHeader {
  const _ParsedHeader({required this.params, required this.salt, required this.nonce, required this.cipherStart});
  final BackupKdfParams params;
  final List<int> salt;
  final List<int> nonce;
  final int cipherStart;
}

/// يقرأ الترويسة ويتحقق منها. يفشل بسرعة وبدون أي اشتقاق مفتاح عند صيغة أو حدود غير مقبولة.
_ParsedHeader _parseHeader(List<int> data) {
  if (!isEncryptedBackupBytes(data) || data.length < _headerLen + _macLen) {
    throw BackupFormatException(_kCorruptMessage);
  }
  final bd = ByteData.sublistView(Uint8List.fromList(data));
  final version = bd.getUint8(4);
  final kdf = bd.getUint8(5);
  if (version != kBackupCryptoVersion || kdf != _kdfArgon2id) {
    throw BackupFormatException(_kCorruptMessage);
  }
  final params = BackupKdfParams(
    memoryKiB: bd.getUint32(6, Endian.little),
    iterations: bd.getUint8(10),
    parallelism: bd.getUint8(11),
  );
  if (!params.withinAcceptanceBounds) {
    throw BackupFormatException(_kCorruptMessage);
  }
  return _ParsedHeader(
    params: params,
    salt: data.sublist(12, 12 + _saltLen),
    nonce: data.sublist(12 + _saltLen, 12 + _saltLen + _nonceLen),
    cipherStart: _headerLen,
  );
}

final Xchacha20 _cipher = Xchacha20(macAlgorithm: Poly1305());

Uint8List _headerBytes(BackupKdfParams params, List<int> salt, List<int> nonce) {
  final out = Uint8List(_headerLen);
  final bd = ByteData.sublistView(out);
  out.setRange(0, 4, kBackupEncryptedMagic);
  bd.setUint8(4, kBackupCryptoVersion);
  bd.setUint8(5, _kdfArgon2id);
  bd.setUint32(6, params.memoryKiB, Endian.little);
  bd.setUint8(10, params.iterations);
  bd.setUint8(11, params.parallelism);
  out.setRange(12, 12 + _saltLen, salt);
  out.setRange(12 + _saltLen, _headerLen, nonce);
  return out;
}

/// يشفّر بايتات النسخة الاحتياطية بعبارة سر. الملح والـ nonce عشوائيان في كل استدعاء،
/// فيختلف الناتج لنفس المدخل — لا يمكن معرفة أن ملفين لهما نفس المحتوى.
Future<List<int>> encryptBackupBytes(
  List<int> plain,
  String passphrase, {
  BackupKdfParams params = const BackupKdfParams(),
}) async {
  final salt = _secureRandomBytes(_saltLen);
  final nonce = _secureRandomBytes(_nonceLen);
  final key = await params.deriveKey(passphrase, salt);
  final box = await _cipher.encrypt(
    plain,
    secretKey: key,
    nonce: nonce,
  );
  final header = _headerBytes(params, salt, nonce);
  return Uint8List.fromList([...header, ...box.cipherText, ...box.mac.bytes]);
}

/// يفك تشفير ملف مشفّر. الفشل كلّي أو لا شيء: عبارة سر خاطئة، بيانات معدّلة، أو صيغة
/// غير مقبولة ترفع [BackupFormatException] ولا يُعاد أي محتوى جزئي.
Future<List<int>> decryptBackupBytes(List<int> data, String passphrase) async {
  final parsed = _parseHeader(data);
  final cipherText = data.sublist(parsed.cipherStart, data.length - _macLen);
  final mac = Mac(data.sublist(data.length - _macLen));
  final key = await parsed.params.deriveKey(passphrase, parsed.salt);
  try {
    return await _cipher.decrypt(
      SecretBox(cipherText, nonce: parsed.nonce, mac: mac),
      secretKey: key,
    );
  } on SecretBoxAuthenticationError {
    throw BackupFormatException(_kWrongPassphraseMessage);
  }
}

/// يسهّل على مسار الاستعادة: نص JSON عادي يمر كما هو، ملف مشفّر يُفك أولًا.
Future<String> backupTextFromPickedBytes(List<int> bytes, {String? passphrase}) async {
  if (!isEncryptedBackupBytes(bytes)) return utf8.decode(bytes);
  if (passphrase == null) {
    throw BackupFormatException(tr('هذا الملف مشفّر ويحتاج عبارة سر النسخة الاحتياطية.', 'This file is encrypted and needs the backup passphrase.'));
  }
  return utf8.decode(await decryptBackupBytes(bytes, passphrase));
}
