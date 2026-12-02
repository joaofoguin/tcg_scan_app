import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Uma linha de texto encontrada na foto, com a posição dela.
class LinhaLida {
  final String texto;
  final double topo; // distância do topo da imagem
  final double altura; // altura das letras (texto maior = título)

  const LinhaLida(this.texto, {required this.topo, required this.altura});
}

/// O que conseguimos extrair da foto da carta.
class DadosLidos {
  final String? nome; // ex.: "Charizard ex"
  final String? numeroLocal; // ex.: "006"
  final String? totalColecao; // ex.: "165"

  const DadosLidos({this.nome, this.numeroLocal, this.totalColecao});

  bool get leuAlgo => nome != null || numeroLocal != null;

  /// Número como impresso na carta: "006/165".
  String? get numeroCompleto {
    if (numeroLocal == null) return null;
    return totalColecao == null ? numeroLocal : '$numeroLocal/$totalColecao';
  }
}

/// Lê o texto impresso na carta usando o ML Kit do Google.
/// O reconhecimento roda no próprio aparelho, sem internet.
class ReconhecimentoService {
  /// O ML Kit só existe no Android/iOS (não funciona no navegador).
  static bool get disponivel =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<DadosLidos> lerCarta(String caminhoFoto) async {
    final leitor = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final resultado =
          await leitor.processImage(InputImage.fromFilePath(caminhoFoto));

      // Transforma o resultado do ML Kit nas nossas linhas simples.
      final linhas = resultado.blocks
          .expand((bloco) => bloco.lines)
          .map((linha) => LinhaLida(
                linha.text,
                topo: linha.boundingBox.top,
                altura: linha.boundingBox.height,
              ))
          .toList();

      return interpretarTextoDaCarta(linhas);
    } finally {
      await leitor.close(); // libera o modelo da memória
    }
  }
}

// ---------------------------------------------------------------------------
// Interpretação do texto (separada do ML Kit para poder ser testada).
// ---------------------------------------------------------------------------

/// Palavras que aparecem perto do nome, mas não são o nome.
final RegExp _palavrasDoCabecalho = RegExp(
  r'^(basic|basico|básico|stage|estagio|estágio|trainer|treinador|item|'
  r'supporter|apoiador|stadium|estadio|estádio|tool|ferramenta|energy|'
  r'energia|evolves|evolui|hp|ps|put|coloque)\b',
  caseSensitive: false,
);

/// Encontra o nome e o número da carta no meio de todas as linhas lidas.
DadosLidos interpretarTextoDaCarta(List<LinhaLida> linhas) {
  if (linhas.isEmpty) return const DadosLidos();

  final (numeroLocal, total) = _encontrarNumero(linhas);
  return DadosLidos(
    nome: _encontrarNome(linhas),
    numeroLocal: numeroLocal,
    totalColecao: total,
  );
}

/// O número fica embaixo, no formato "006/165" (ou "TG05/TG30").
/// O OCR às vezes troca 0 por O e 1 por l/I, então corrigimos isso.
(String?, String?) _encontrarNumero(List<LinhaLida> linhas) {
  final padrao = RegExp(
    '($_prefixosDeNumero?[0-9OoIl]{1,3})\\s*/\\s*'
    '($_prefixosDeNumero?[0-9OoIl]{2,3})(?![0-9])',
  );

  // Começa pelas linhas mais de baixo da carta.
  final ordenadas = [...linhas]..sort((a, b) => b.topo.compareTo(a.topo));
  for (final linha in ordenadas) {
    final achado = padrao.firstMatch(linha.texto);
    if (achado == null) continue;

    final local = _corrigirDigitos(achado.group(1)!);
    final total = _corrigirDigitos(achado.group(2)!);
    // Precisa ter pelo menos um dígito de verdade em cada parte.
    if (local.contains(RegExp(r'\d')) && total.contains(RegExp(r'\d'))) {
      return (local, total);
    }
  }
  return (null, null);
}

/// Prefixos que existem de verdade nos números de cartas especiais
/// (Trainer Gallery, Galarian Gallery, promos...). Uma letra solta, como
/// o "O" de "O25", é um dígito lido errado, não um prefixo.
const String _prefixosDeNumero = r'(?:TG|GG|SV|SWSH|SM|XY|BW|RC)';

String _corrigirDigitos(String texto) {
  // Só corrige letras confundidas na parte numérica (depois do prefixo).
  final prefixo = RegExp('^$_prefixosDeNumero').stringMatch(texto) ?? '';
  final resto = texto
      .substring(prefixo.length)
      .replaceAll(RegExp('[Oo]'), '0')
      .replaceAll(RegExp('[Il]'), '1');
  return '$prefixo$resto';
}

/// O nome é o texto maior na parte de cima da carta.
String? _encontrarNome(List<LinhaLida> linhas) {
  final topoTexto = linhas.map((l) => l.topo).reduce((a, b) => a < b ? a : b);
  final fimTexto =
      linhas.map((l) => l.topo + l.altura).reduce((a, b) => a > b ? a : b);
  final limiteDoTopo = topoTexto + (fimTexto - topoTexto) * 0.25;

  final candidatas = linhas
      .where((l) => l.topo <= limiteDoTopo)
      .map((l) => (linha: l, nome: _limparNome(l.texto)))
      .where((c) => c.nome != null)
      .toList()
    // A maior letra costuma ser o nome.
    ..sort((a, b) => b.linha.altura.compareTo(a.linha.altura));

  return candidatas.isEmpty ? null : candidatas.first.nome;
}

/// Tira "HP 330", números soltos e símbolos; devolve null se não sobrar nome.
String? _limparNome(String texto) {
  var nome = texto.trim();
  if (_palavrasDoCabecalho.hasMatch(nome)) return null;

  nome = nome
      .replaceAll(RegExp(r'\s*(HP|PS)\s*\d+.*$', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s*\d+\s*(HP|PS)?\s*$', caseSensitive: false), '')
      .replaceAll(RegExp(r"[^A-Za-zÀ-ÿ0-9' .:\-]"), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  final letras = nome.replaceAll(RegExp(r'[^A-Za-zÀ-ÿ]'), '');
  return letras.length >= 3 ? nome : null;
}
