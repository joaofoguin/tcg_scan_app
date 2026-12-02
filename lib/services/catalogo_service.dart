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
    return _cartaDoJson(json, status);
  }

  /// Identifica a carta a partir do que foi lido na foto.
  /// 1º tenta pelo número ("006/165"): acha as coleções com 165 cartas
  ///    e pega a carta 6 de cada uma (o nome desempata se houver várias);
  /// 2º se não der, procura pelo nome e filtra pelo número.
  /// Devolve null se não encontrar.
  Future<Carta?> identificarCarta({
    String? nome,
    String? numeroLocal,
    String? totalColecao,
    required StatusCarta status,
  }) async {
    final total = int.tryParse(totalColecao ?? '');
    if (numeroLocal != null && total != null) {
      final colecoes = (await _carregarColecoes())
          .where((c) => c.totalOficial == total)
          .take(8)
          .toList();

      final candidatas = <Map<String, dynamic>>[];
      for (final colecao in colecoes) {
        final uri = Uri.parse(
          '$_urlBase/sets/${colecao.id}/${Uri.encodeComponent(numeroLocal)}',
        );
        try {
          candidatas.add(jsonDecode(await _get(uri)) as Map<String, dynamic>);
        } on CatalogoException catch (e) {
          if (e.mensagem != _mensagemNaoEncontrada) rethrow;
        }
      }

      if (candidatas.length == 1 || (candidatas.isNotEmpty && nome == null)) {
        return _cartaDoJson(candidatas.first, status);
      }
      if (candidatas.length > 1) {
        // Várias coleções com o mesmo total: o nome lido desempata.
        final escolhida = candidatas.firstWhere(
          (json) => _nomesParecidos(json['name'] as String? ?? '', nome!),
          orElse: () => candidatas.first,
        );
        return _cartaDoJson(escolhida, status);
      }
    }

    if (nome != null) {
      final resultados = await buscarPorNome(nome);
      final doNumero = numeroLocal == null
          ? <CartaCatalogo>[]
          : resultados
              .where((c) =>
                  _normalizarNumero(c.numeroLocal) ==
                  _normalizarNumero(numeroLocal))
              .toList();
      if (doNumero.isNotEmpty) {
        return criarCartaDoCatalogo(doNumero.first.id, status: status);
      }
    }
    return null;
  }

  List<_ColecaoResumo>? _colecoesEmCache;

  /// Lista de coleções (com o total de cartas), guardada após a 1ª busca.
  Future<List<_ColecaoResumo>> _carregarColecoes() async {
    if (_colecoesEmCache != null) return _colecoesEmCache!;
    final lista =
        jsonDecode(await _get(Uri.parse('$_urlBase/sets'))) as List<dynamic>;
    _colecoesEmCache = lista
        .map((item) => item as Map<String, dynamic>)
        .where((json) => !_ehDoTcgPocket(json['id'] as String))
        .map((json) => _ColecaoResumo(
              json['id'] as String,
              (json['cardCount'] as Map<String, dynamic>?)?['official'] as int?,
            ))
        .toList();
    return _colecoesEmCache!;
  }

  String _normalizarNumero(String numero) =>
      numero.toUpperCase().replaceFirst(RegExp(r'^0+(?=\d)'), '');

  bool _nomesParecidos(String a, String b) {
    String simples(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final x = simples(a), y = simples(b);
    return x.isNotEmpty && y.isNotEmpty && (x.contains(y) || y.contains(x));
  }

  /// Converte o JSON de uma carta do catálogo em uma [Carta].
  Carta _cartaDoJson(Map<String, dynamic> json, StatusCarta status) {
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
      catalogoId: json['id'] as String?,
      criadaEm: DateTime.now(),
    );
  }

  /// Faz o GET e transforma cada problema em uma mensagem amigável.
  Future<String> _get(Uri uri) async {
    try {
      final resposta = await http.get(uri).timeout(_tempoLimite);
      if (resposta.statusCode == 404) {
        throw const CatalogoException(_mensagemNaoEncontrada);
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

const String _mensagemNaoEncontrada = 'Carta não encontrada no catálogo.';

/// Dados mínimos de uma coleção, usados para identificar a carta pelo número.
class _ColecaoResumo {
  final String id;
  final int? totalOficial;
  const _ColecaoResumo(this.id, this.totalOficial);
}
