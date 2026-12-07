import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

// ─────────────────────────────────────────
// Serviço — Cloudinary (fotos dos pets)
// Upload "unsigned" pelo preset do app; a URL devolvida vai para o campo
// `foto` do pet no Firestore. Mesma pasta usada pelo tools/importar_sistemapet/fotos.js.
// ─────────────────────────────────────────

class CloudinaryService {
  static const _cloudName = 'da0v9stin';
  static const _uploadPreset = 'casapetzen-app';
  static const _pasta = 'pets';
  static const _url =
      'https://api.cloudinary.com/v1_1/$_cloudName/image/upload';

  Future<String?> uploadImagem(File imagem) async {
    try {
      final request = http.MultipartRequest('POST', Uri.parse(_url));
      request.fields['upload_preset'] = _uploadPreset;
      request.fields['folder'] = _pasta;
      request.files.add(await http.MultipartFile.fromPath('file', imagem.path));
      final response = await request.send();
      final body = await response.stream.bytesToString();
      final json = jsonDecode(body);
      if (response.statusCode == 200) return json['secure_url'] as String;
      debugPrint('Cloudinary erro: ${json['error']?['message']}');
      return null;
    } catch (e) {
      debugPrint('Erro no upload: $e');
      return null;
    }
  }
}
