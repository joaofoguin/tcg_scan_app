import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:http/http.dart' as http;

import '../models/carta.dart';
import '../models/carta_catalogo.dart';
import '../utils/tipos_carta.dart';
import 'comparador_imagem.dart';
import 'reconhecimento_service.dart'
    show nomeBaseParaBusca, nomesParecidos, semelhancaDeCodigo;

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
  ///
  /// Filtros opcionais, aplicados pela própria API:
  /// - [categoria]: "Pokemon", "Trainer" ou "Energy";
  /// - [tipoIngles]: tipo do Pokémon em inglês ("Fire", "Water"...).
  Future<List<CartaCatalogo>> buscarPorNome(
    String nome, {
    String? categoria,
    String? tipoIngles,
  }) async {
    final uri = Uri.parse('$_urlBase/cards').replace(queryParameters: {
      if (nome.isNotEmpty) 'name': nome,
      'pagination:itemsPerPage': '150',
      if (categoria != null) 'category': categoria,
      if (tipoIngles != null) 'types': tipoIngles,
    });

    final corpo = await _get(uri);
    final lista = jsonDecode(corpo) as List<dynamic>;

    return lista
        .map((item) => CartaCatalogo.fromJson(item as Map<String, dynamic>))
        .where((carta) => !_ehDoTcgPocket(carta.id))
        .toList();
  }

  /// Ordena as cartas pela data de lançamento da coleção.
  Future<List<CartaCatalogo>> ordenarPorLancamento(
    List<CartaCatalogo> cartas, {
    bool maisRecentesPrimeiro = true,
  }) async {
    final ordem = await _ordemDasColecoes();
    int posicao(CartaCatalogo c) => ordem[_idDaColecao(c.id)] ?? -1;
    final ordenadas = [...cartas]..sort((a, b) => maisRecentesPrimeiro
        ? posicao(b).compareTo(posicao(a))
        : posicao(a).compareTo(posicao(b)));
    return ordenadas;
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
  ///    e pega a carta 6 de cada uma. Se mais de uma coleção tiver esse
  ///    total (ex.: Scarlet & Violet e Chilling Reign têm 198), desempata
  ///    com [_desempatar];
  /// 2º se não der, procura pelo nome e filtra pelo número.
  /// Devolve null se não encontrar.
  Future<Carta?> identificarCarta({
    String? nome,
    String? numeroLocal,
    String? totalColecao,
    String? codigoColecaoLido,
    String? caminhoFoto,
    required StatusCarta status,
  }) async {
    final total = int.tryParse(totalColecao ?? '');
    if (numeroLocal != null && total != null) {
      // Mais recentes primeiro: quem escaneia hoje costuma ter cartas novas.
      final colecoes = (await _carregarColecoes())
          .where((c) => c.totalOficial == total)
          .toList()
          .reversed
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

      if (candidatas.length == 1) return _cartaDoJson(candidatas.first, status);
      if (candidatas.length > 1) {
        final escolhida = await _desempatar(
          candidatas,
          nome: nome,
          codigoColecaoLido: codigoColecaoLido,
          caminhoFoto: caminhoFoto,
        );
        return _cartaDoJson(escolhida, status);
      }
    }

    if (nome != null) {
      // Busca pelo nome sem "ex"/"V"...: o logo estilizado costuma ser
      // lido errado, mas o resto do nome não.
      final base = nomeBaseParaBusca(nome);
      if (base.replaceAll(RegExp(r'[^A-Za-z]'), '').length < 4) return null;
      final resultados = await buscarPorNome(base);

      if (numeroLocal != null) {
        var doNumero = resultados
            .where((c) =>
                _normalizarNumero(c.numeroLocal) ==
                _normalizarNumero(numeroLocal))
            .toList();
        // Se o nome lido tem "ex" (separado ou grudado), fica com as
        // cartas ex, quando houver.
        if (RegExp(r'ex$', caseSensitive: false).hasMatch(nome.trim())) {
          final soEx = doNumero
              .where((c) =>
                  RegExp(r'\sex$', caseSensitive: false).hasMatch(c.nome))
              .toList();
          if (soEx.isNotEmpty) doNumero = soEx;
        }
        // Da coleção mais antiga para a mais recente (ordem de lançamento).
        final ordem = await _ordemDasColecoes();
        doNumero.sort((a, b) => (ordem[_idDaColecao(a.id)] ?? -1)
            .compareTo(ordem[_idDaColecao(b.id)] ?? -1));
        if (doNumero.length == 1) {
          return criarCartaDoCatalogo(doNumero.first.id, status: status);
        }
        if (doNumero.length > 1) {
          // Várias coleções têm essa carta com esse número (o total lido
          // devia estar errado): usa o mesmo desempate (código, nome, cores),
          // olhando as mais recentes primeiro.
          final jsons = <Map<String, dynamic>>[];
          for (final c in doNumero.reversed.take(5)) {
            jsons.add(jsonDecode(await _get(
                    Uri.parse('$_urlBase/cards/${Uri.encodeComponent(c.id)}')))
                as Map<String, dynamic>);
          }
          final escolhida = await _desempatar(
            jsons,
            nome: nome,
            codigoColecaoLido: codigoColecaoLido,
            caminhoFoto: caminhoFoto,
          );
          return _cartaDoJson(escolhida, status);
        }
      } else {
        // Sem número: só aceita se o nome apontar para UMA carta,
        // para não adivinhar a edição errada.
        final iguais = resultados
            .where((c) => _simplificar(c.nome) == _simplificar(nome))
            .toList();
        final unica = iguais.length == 1
            ? iguais.first
            : (resultados.length == 1 ? resultados.first : null);
        if (unica != null) {
          return criarCartaDoCatalogo(unica.id, status: status);
        }
      }
    }
    return null;
  }

  String _simplificar(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// Id da coleção a partir do id da carta ("sv03.5-006" → "sv03.5").
  String _idDaColecao(String idCarta) =>
      idCarta.substring(0, idCarta.lastIndexOf('-'));

  /// Posição de cada coleção na ordem de lançamento (a lista de coleções
  /// da API já vem da mais antiga para a mais recente).
  Future<Map<String, int>> _ordemDasColecoes() async {
    final colecoes = await _carregarColecoes();
    return {for (var i = 0; i < colecoes.length; i++) colecoes[i].id: i};
  }

  /// Escolhe entre cartas de coleções diferentes com o mesmo número e total
  /// (a lista vem da coleção mais recente para a mais antiga). Na ordem:
  /// 1. o código da coleção impresso no rodapé ("PAL", "SVI", "MEG"...);
  /// 2. o nome lido (só funciona com cartas em inglês, como o catálogo);
  /// 3. as cores da foto x a imagem oficial de cada candidata (cartas
  ///    diferentes com o mesmo número costumam ser bem diferentes);
  /// 4. se nada decidir, a coleção mais recente.
  Future<Map<String, dynamic>> _desempatar(
    List<Map<String, dynamic>> candidatas, {
    String? nome,
    String? codigoColecaoLido,
    String? caminhoFoto,
  }) async {
    // 1. Código da coleção.
    if (codigoColecaoLido != null) {
      final notas = <(Map<String, dynamic>, int)>[];
      for (final json in candidatas) {
        final idColecao = (json['set'] as Map<String, dynamic>?)?['id'];
        final codigo =
            idColecao is String ? await _codigoDaColecao(idColecao) : null;
        notas.add((
          json,
          codigo == null ? 0 : semelhancaDeCodigo(codigoColecaoLido, codigo),
        ));
      }
      notas.sort((a, b) => b.$2.compareTo(a.$2));
      // Pelo menos 2 letras em comum, e melhor que as outras.
      if (notas.first.$2 >= 2 && notas.first.$2 > notas[1].$2) {
        return notas.first.$1;
      }
    }

    // 2. Nome.
    if (nome != null) {
      final comNome = candidatas
          .where((json) => nomesParecidos(nome, json['name'] as String? ?? ''))
          .toList();
      if (comNome.length == 1) return comNome.first;
    }

    // 3. Cores da foto.
    if (caminhoFoto != null) {
      final corDaFoto = await compute(assinaturaDaFotoDaCamera, caminhoFoto);
      if (corDaFoto != null) {
        final notas = <(Map<String, dynamic>, double)>[];
        for (final json in candidatas) {
          final cor = await _assinaturaDaImagem(
              json['id'] as String, json['image'] as String?);
          if (cor != null) notas.add((json, semelhancaDeCor(corDaFoto, cor)));
        }
        notas.sort((a, b) => b.$2.compareTo(a.$2));
        if (notas.length >= 2 &&
            notas.first.$2 >= limiteSemelhanca &&
            notas.first.$2 - notas[1].$2 >= margemSemelhanca) {
          return notas.first.$1;
        }
      }
    }

    // 4. A mais recente.
    return candidatas.first;
  }

  /// Códigos oficiais das coleções ("sv02" → "PAL"), guardados após a 1ª vez.
  final Map<String, String?> _codigosEmCache = {};

  Future<String?> _codigoDaColecao(String idColecao) async {
    if (_codigosEmCache.containsKey(idColecao)) {
      return _codigosEmCache[idColecao];
    }
    try {
      final json =
          jsonDecode(await _get(Uri.parse('$_urlBase/sets/$idColecao')))
              as Map<String, dynamic>;
      final codigo = (json['abbreviation']
          as Map<String, dynamic>?)?['official'] as String?;
      _codigosEmCache[idColecao] = codigo;
      return codigo;
    } on CatalogoException {
      return null;
    }
  }

  /// Usado quando o OCR leu o nome, mas não o número (comum em cartas ex,
  /// com o número sobre fundo brilhante). Se o nome tiver várias edições,
  /// escolhe aquela cuja imagem oficial mais se parece com a foto da
  /// câmera, comparando as "impressões digitais" (dHash) das imagens.
  /// Devolve null quando não há uma edição claramente mais parecida.
  Future<Carta?> identificarPorNomeEImagem({
    required String nome,
    required String caminhoFoto,
    required StatusCarta status,
  }) async {
    final base = nomeBaseParaBusca(nome);
    if (base.replaceAll(RegExp(r'[^A-Za-z]'), '').length < 4) return null;

    // Se o nome lido tem o sufixo "ex", só valem edições "ex" (senão
    // "Charizard ex" traria todos os Charizard normais junto).
    final lidoEhEx = RegExp(r'\sex$', caseSensitive: false).hasMatch(nome);
    final candidatas = (await buscarPorNome(base))
        .where((c) =>
            c.imagemBase != null &&
            nomesParecidos(nome, c.nome) &&
            (!lidoEhEx ||
                RegExp(r'\sex$', caseSensitive: false).hasMatch(c.nome)))
        .toList();
    if (candidatas.isEmpty) return null;
    if (candidatas.length == 1) {
      return criarCartaDoCatalogo(candidatas.first.id, status: status);
    }
    // Nome com edições demais (ex.: "Pikachu"): comparar todas seria lento
    // e pouco confiável. Aí só o número resolve.
    if (candidatas.length > 12) return null;

    final corDaFoto = await compute(assinaturaDaFotoDaCamera, caminhoFoto);
    if (corDaFoto == null) return null;

    final notas = <(CartaCatalogo, double)>[];
    for (final candidata in candidatas) {
      final cor = await _assinaturaDaImagem(candidata.id, candidata.imagemBase);
      if (cor != null) {
        notas.add((candidata, semelhancaDeCor(corDaFoto, cor)));
      }
    }
    if (notas.isEmpty) return null;
    notas.sort((a, b) => b.$2.compareTo(a.$2)); // mais parecida primeiro

    // Aceita só se a mais parecida tiver boa semelhança E for claramente
    // melhor que a segunda; senão, prefere pedir o número a adivinhar.
    final melhor = notas.first;
    final segunda = notas.length > 1 ? notas[1].$2 : 0.0;
    if (melhor.$2 >= limiteSemelhanca &&
        melhor.$2 - segunda >= margemSemelhanca) {
      return criarCartaDoCatalogo(melhor.$1.id, status: status);
    }
    return null;
  }

  /// Semelhança mínima de cor para aceitar uma edição, e a vantagem mínima
  /// sobre a segunda colocada (valores ajustados com fotos simuladas).
  static const double limiteSemelhanca = 0.5;
  static const double margemSemelhanca = 0.1;

  /// Assinaturas das imagens oficiais já calculadas (não baixa duas vezes).
  final Map<String, List<double>?> _assinaturasEmCache = {};

  Future<List<double>?> _assinaturaDaImagem(
      String idCarta, String? imagemBase) async {
    if (imagemBase == null) return null;
    if (_assinaturasEmCache.containsKey(idCarta)) {
      return _assinaturasEmCache[idCarta];
    }
    try {
      final resposta = await http
          .get(Uri.parse('$imagemBase/low.png'))
          .timeout(_tempoLimite);
      if (resposta.statusCode != 200) return null;
      final assinatura = await compute(assinaturaDosBytes, resposta.bodyBytes);
      _assinaturasEmCache[idCarta] = assinatura;
      return assinatura;
    } on Exception {
      return null; // sem internet: essa carta fica de fora da comparação
    }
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
