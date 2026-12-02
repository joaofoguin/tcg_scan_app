import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/carta.dart';
import '../models/carta_catalogo.dart';
import '../utils/tipos_carta.dart';

/// Erro com uma mensagem pronta para mostrar ao usuário.
class CatalogoException implements Exception {
  final String mensagem;
  const CatalogoException(this.mensagem);

  @override
  String toString() => mensagem;
}

/// Busca cartas no catálogo público TCGdex (https://tcgdex.dev).
/// A API é gratuita e não precisa de chave. Usamos o catálogo em inglês,
/// que é o mais completo, e traduzimos tipo e raridade para português.
class CatalogoService {
  static const String _urlBase = 'https://api.tcgdex.net/v2/en';
  static const Duration _tempoLimite = Duration(seconds: 15);

  /// Procura cartas cujo nome contenha o texto digitado.
  Future<List<CartaCatalogo>> buscarPorNome(String nome) async {
    final uri = Uri.parse('$_urlBase/cards').replace(queryParameters: {
      'name': nome,
      'pagination:itemsPerPage': '150',
    });

    final corpo = await _get(uri);
    final lista = jsonDecode(corpo) as List<dynamic>;

    return lista
        .map((item) => CartaCatalogo.fromJson(item as Map<String, dynamic>))
        .where((carta) => !_ehDoTcgPocket(carta.id))
        .toList();
  }

  /// Busca os detalhes de uma carta e já devolve uma [Carta] pronta
  /// para ser salva na coleção ou na lista de desejos.
  Future<Carta> criarCartaDoCatalogo(
    String idCatalogo, {
    required StatusCarta status,
  }) async {
    final uri = Uri.parse('$_urlBase/cards/${Uri.encodeComponent(idCatalogo)}');
    final corpo = await _get(uri);
    final json = jsonDecode(corpo) as Map<String, dynamic>;

    final colecao = json['set'] as Map<String, dynamic>? ?? {};
    final totalOficial =
        (colecao['cardCount'] as Map<String, dynamic>?)?['official'];
    final numeroLocal = json['localId'] as String? ?? '';
    final tipos = (json['types'] as List<dynamic>?)?.cast<String>() ?? [];

    return Carta(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      nome: json['name'] as String? ?? '',
      // Monta o número como aparece na carta: "006/165".
      numero: totalOficial != null ? '$numeroLocal/$totalOficial' : numeroLocal,
      colecao: colecao['name'] as String? ?? '',
      tipo: traduzirTipo(
        tipos.isEmpty ? null : tipos.first,
        json['category'] as String?,
      ),
      raridade: traduzirRaridade(json['rarity'] as String?),
      quantidade: 1,
      status: status,
      imagemUrl: json['image'] as String?,
      catalogoId: idCatalogo,
      criadaEm: DateTime.now(),
    );
  }

  /// Faz o GET e transforma cada problema em uma mensagem amigável.
  Future<String> _get(Uri uri) async {
    try {
      final resposta = await http.get(uri).timeout(_tempoLimite);
      if (resposta.statusCode == 404) {
        throw const CatalogoException('Carta não encontrada no catálogo.');
      }
      if (resposta.statusCode != 200) {
        throw CatalogoException(
          'O catálogo está com problemas (erro ${resposta.statusCode}). '
          'Tente novamente mais tarde.',
        );
      }
      return utf8.decode(resposta.bodyBytes);
    } on TimeoutException {
      throw const CatalogoException(
        'O catálogo demorou demais para responder. Tente novamente.',
      );
    } on http.ClientException {
      throw const CatalogoException(
        'Sem conexão com a internet. Verifique o Wi-Fi ou os dados móveis.',
      );
    }
  }

  /// O TCGdex também lista as cartas do jogo digital "TCG Pocket"
  /// (coleções A1, A2..., B1..., P-A), que não existem em papel.
  bool _ehDoTcgPocket(String id) => RegExp(r'^(A\d|B\d|P-A)').hasMatch(id);
}
