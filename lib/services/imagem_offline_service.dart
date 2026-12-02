import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Guarda no aparelho (SharedPreferences) a imagem oficial de cada carta,
/// para ela aparecer também sem internet.
///
/// A imagem é baixada na versão pequena ("low", ~25 KB) e salva como texto
/// base64 em uma chave própria por carta (`imagem_offline:` + url), separada
/// da lista de cartas, para a coleção continuar leve de carregar.
class ImagemOfflineService {
  static const String _prefixo = 'imagem_offline:';

  /// Cópia em memória, para não decodificar a mesma imagem várias vezes.
  static final Map<String, Uint8List> _memoria = {};

  /// Downloads em andamento (duas telas pedindo a mesma imagem esperam o
  /// mesmo download, em vez de baixar duas vezes).
  static final Map<String, Future<Uint8List?>> _baixando = {};

  /// Imagem salva da carta, se houver; se não houver, baixa e salva.
  /// Devolve null sem internet e sem imagem salva.
  static Future<Uint8List?> obter(String imagemUrl) async {
    final salva = await carregarSalva(imagemUrl);
    if (salva != null) return salva;
    return baixarESalvar(imagemUrl);
  }

  /// Só lê o que já está salvo no aparelho (não usa a internet).
  static Future<Uint8List?> carregarSalva(String imagemUrl) async {
    final emMemoria = _memoria[imagemUrl];
    if (emMemoria != null) return emMemoria;

    final prefs = await SharedPreferences.getInstance();
    final texto = prefs.getString('$_prefixo$imagemUrl');
    if (texto == null) return null;
    final bytes = base64Decode(texto);
    _memoria[imagemUrl] = bytes;
    return bytes;
  }

  /// Baixa a imagem pequena da carta e guarda no SharedPreferences.
  static Future<Uint8List?> baixarESalvar(String imagemUrl) {
    return _baixando[imagemUrl] ??=
        _baixar(imagemUrl).whenComplete(() => _baixando.remove(imagemUrl));
  }

  static Future<Uint8List?> _baixar(String imagemUrl) async {
    try {
      final resposta = await http
          .get(Uri.parse('$imagemUrl/low.webp'))
          .timeout(const Duration(seconds: 15));
      if (resposta.statusCode != 200) return null;

      final bytes = resposta.bodyBytes;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_prefixo$imagemUrl', base64Encode(bytes));
      _memoria[imagemUrl] = bytes;
      return bytes;
    } catch (e) {
      return null; // sem internet: tenta de novo numa próxima vez
    }
  }

  /// Apaga a imagem salva (quando nenhuma carta usa mais essa imagem).
  static Future<void> remover(String imagemUrl) async {
    _memoria.remove(imagemUrl);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_prefixo$imagemUrl');
  }
}
