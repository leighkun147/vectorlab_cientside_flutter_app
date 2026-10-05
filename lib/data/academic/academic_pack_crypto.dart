/// OpenSSL AES-256-CBC decrypt — TMA `opensslAes.js` / `academicPackCrypto.js`.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

import '../../core/config/api_config.dart';

const academicPackCryptoVersion = 'vl_academic_v1';
const _defaultSalt = '_vl_master_salt_2026';

String getAcademicPackMasterSalt() =>
    ApiConfig.academicPackSalt.isNotEmpty
        ? ApiConfig.academicPackSalt
        : _defaultSalt;

String deriveAcademicPackSecretKey(String r2Key, [String? salt]) {
  final key = r2Key.trim();
  if (key.isEmpty) {
    throw StateError('r2Key is required for academic pack decryption');
  }
  return '$key${salt ?? getAcademicPackMasterSalt()}';
}

bool isEncryptedEnvelope(dynamic value) {
  if (value is! Map) return false;
  return value['encrypted'] == true &&
      value['cipherText'] is String &&
      (value['cipherText'] as String).isNotEmpty;
}

Uint8List _md5(Uint8List data) {
  return Uint8List.fromList(md5.convert(data).bytes);
}

Uint8List _concat(List<Uint8List> parts) {
  final total = parts.fold<int>(0, (n, p) => n + p.length);
  final out = Uint8List(total);
  var offset = 0;
  for (final p in parts) {
    out.setRange(offset, offset + p.length, p);
    offset += p.length;
  }
  return out;
}

({Uint8List key, Uint8List iv}) _evpBytesToKey(
  String passwordUtf8,
  Uint8List salt,
  int keyLen,
  int ivLen,
) {
  final pass = Uint8List.fromList(utf8.encode(passwordUtf8));
  var data = Uint8List(0);
  var prev = Uint8List(0);
  while (data.length < keyLen + ivLen) {
    prev = _md5(_concat([prev, pass, salt]));
    data = _concat([data, prev]);
  }
  return (
    key: data.sublist(0, keyLen),
    iv: data.sublist(keyLen, keyLen + ivLen),
  );
}

String aesDecryptOpenSsl(String cipherTextB64, String passphrase) {
  final raw = base64Decode(cipherTextB64);
  if (raw.length < 16) {
    throw StateError('Invalid OpenSSL salted cipherText');
  }
  final prefix = utf8.decode(raw.sublist(0, 8));
  if (prefix != 'Salted__') {
    throw StateError('Invalid OpenSSL salted cipherText');
  }
  final salt = raw.sublist(8, 16);
  final ciphertext = raw.sublist(16);
  final derived = _evpBytesToKey(passphrase, salt, 32, 16);

  final cipher = PaddedBlockCipher('AES/CBC/PKCS7')
    ..init(
      false,
      PaddedBlockCipherParameters(
        ParametersWithIV(KeyParameter(derived.key), derived.iv),
        null,
      ),
    );
  final decrypted = cipher.process(ciphertext);
  return utf8.decode(decrypted);
}

dynamic decryptAcademicPack(Map<String, dynamic> envelope, String r2Key) {
  if (!isEncryptedEnvelope(envelope)) {
    return envelope;
  }
  final secretKey = deriveAcademicPackSecretKey(r2Key);
  final text =
      aesDecryptOpenSsl(envelope['cipherText'].toString(), secretKey);
  return jsonDecode(text);
}

/// Turn Worker encrypted envelope into pack body (questions / cards / array).
Map<String, dynamic> resolvePackPayload(
  Map<String, dynamic> data,
  String r2Key,
) {
  if (!isEncryptedEnvelope(data)) {
    throw StateError('Pack response must be encrypted');
  }
  final decrypted = decryptAcademicPack(data, r2Key);
  final base = <String, dynamic>{
    'packType': data['packType'],
    'r2Key': data['r2Key'] ?? r2Key,
    'packId': data['packId'],
    'fileCount': data['fileCount'],
  };
  if (decrypted is List) {
    return {...base, 'questions': decrypted};
  }
  if (decrypted is Map) {
    return {...base, ...Map<String, dynamic>.from(decrypted)};
  }
  throw StateError('Decrypted academic pack is empty');
}
