import 'dart:io';

import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;

import 'comparador_imagem.dart';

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
  /// Texto antes do número no rodapé, onde fica o código da coleção
  /// (ex.: "GPAL" em "GPAL 172/193" → coleção PAL). Vem com erros do OCR.
  final String? codigoColecaoLido;

  const DadosLidos({
    this.nome,
    this.numeroLocal,
    this.totalColecao,
    this.codigoColecaoLido,
  });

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

  /// O leitor é criado uma vez e reaproveitado em todos os quadros do scan
  /// (carregar o modelo a cada leitura deixaria o scan bem mais lento).
  TextRecognizer? _leitor;
  TextRecognizer get _leitorAtivo =>
      _leitor ??= TextRecognizer(script: TextRecognitionScript.latin);

  /// Libera o modelo da memória (chamar ao sair da tela de scan).
  Future<void> fechar() async {
    await _leitor?.close();
    _leitor = null;
  }

  Future<DadosLidos> lerCarta(String caminhoFoto) async {
    // 1ª leitura: a imagem inteira (acha o nome e, se der, o número).
    var dados = interpretarTextoDaCarta(await _lerLinhas(caminhoFoto));
    if (dados.numeroLocal != null) return dados;

    // 2ª leitura: o número é pequeno e muitas vezes fica sobre um fundo
    // brilhante (cartas ex, holo). Recorta o rodapé, aumenta e reforça o
    // contraste, e lê de novo só essa parte.
    final caminhoRodape = await compute(prepararRodapeAmpliado, caminhoFoto);
    if (caminhoRodape == null) return dados;
    try {
      final doRodape = interpretarTextoDaCarta(await _lerLinhas(caminhoRodape));
      if (doRodape.numeroLocal != null) {
        dados = DadosLidos(
          nome: dados.nome,
          numeroLocal: doRodape.numeroLocal,
          totalColecao: doRodape.totalColecao,
          codigoColecaoLido: doRodape.codigoColecaoLido,
        );
      }
    } finally {
      // O recorte também é temporário.
      File(caminhoRodape).delete().ignore();
    }
    return dados;
  }

  /// Roda o ML Kit e transforma o resultado nas nossas linhas simples.
  Future<List<LinhaLida>> _lerLinhas(String caminho) async {
    final resultado =
        await _leitorAtivo.processImage(InputImage.fromFilePath(caminho));
    return resultado.blocks
        .expand((bloco) => bloco.lines)
        .map((linha) => LinhaLida(
              linha.text,
              topo: linha.boundingBox.top,
              altura: linha.boundingBox.height,
            ))
        .toList();
  }
}

/// Recorta o rodapé da carta, deixa em tons de cinza com mais contraste e
/// amplia, para o número pequeno ("050/132") ficar legível para o ML Kit.
/// Roda em outro isolate (compute), para não travar a câmera na tela.
/// Devolve o caminho do recorte, ou null se a imagem não puder ser lida.
String? prepararRodapeAmpliado(String caminho) {
  final original = img.decodeImage(File(caminho).readAsBytesSync());
  if (original == null) return null;
  // Área visível na tela de scan (já com a rotação da foto aplicada).
  final carta = areaVisivelDaCarta(original);

  // Rodapé: os 40% de baixo dessa área (cobre a carta mesmo se ela não
  // estiver ocupando a moldura toda).
  final topoRecorte = (carta.height * 0.6).round();
  var rodape = img.copyCrop(
    carta,
    x: 0,
    y: topoRecorte,
    width: carta.width,
    height: carta.height - topoRecorte,
  );

  rodape = img.grayscale(rodape);
  rodape = img.adjustColor(rodape, contrast: 1.5);
  // Amplia até uns 1600 px de largura (letras com mais pixels).
  final escala = (1600 / rodape.width).clamp(1.5, 3.0);
  rodape = img.copyResize(
    rodape,
    width: (rodape.width * escala).round(),
    interpolation: img.Interpolation.cubic,
  );

  final destino = '${caminho}_rodape.jpg';
  File(destino).writeAsBytesSync(img.encodeJpg(rodape, quality: 92));
  return destino;
}

// ---------------------------------------------------------------------------
// Interpretação do texto (separada do ML Kit para poder ser testada).
// ---------------------------------------------------------------------------

/// Palavras que aparecem perto do nome, mas não são o nome.
final RegExp _palavrasDoCabecalho = RegExp(
  // "jtem"/"ltem": o OCR costuma ler o "I" de "Item" como J ou l.
  r'^(basic|basico|básico|stage|estagio|estágio|trainer|treinador|item|'
  r'jtem|ltem|1tem|supporter|apoiador|stadium|estadio|estádio|tool|'
  r'ferramenta|energy|energia|evolves|evolui|hp|ps|put|coloque)\b',
  caseSensitive: false,
);

/// Encontra o nome e o número da carta no meio de todas as linhas lidas.
DadosLidos interpretarTextoDaCarta(List<LinhaLida> linhas) {
  if (linhas.isEmpty) return const DadosLidos();

  final (numeroLocal, total, codigo) = _encontrarNumero(linhas);
  return DadosLidos(
    nome: _encontrarNome(linhas),
    numeroLocal: numeroLocal,
    totalColecao: total,
    codigoColecaoLido: codigo,
  );
}

/// O número fica embaixo, no formato "006/165" (ou "TG05/TG30").
/// O OCR às vezes troca 0 por O e 1 por l/I, então corrigimos isso.
/// Devolve também o texto antes do número (código da coleção).
(String?, String?, String?) _encontrarNumero(List<LinhaLida> linhas) {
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
      final antes = linha.texto.substring(0, achado.start).trim();
      return (local, total, antes.isEmpty ? null : antes);
    }
  }
  return (null, null, null);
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
  if (candidatas.isEmpty) return null;

  // Em cartas de treinador há um subtítulo logo abaixo do nome ("Ancient",
  // "Ghetsis", "Professor Sada") que às vezes sai um pouco maior. Entre as
  // linhas quase do mesmo tamanho (até 15% menores), fica a mais de cima.
  final maiorAltura = candidatas.first.linha.altura;
  final quaseDoMesmoTamanho = candidatas
      .where((c) => c.linha.altura >= maiorAltura * 0.85)
      .toList()
    ..sort((a, b) => a.linha.topo.compareTo(b.linha.topo));
  return quaseDoMesmoTamanho.first.nome;
}

/// Linhas de evolução: "Evolui de Electrike", "Evolves from Charmeleon",
/// "A forma Megaevoluída de Manectric". Mesmo lidas com erro pelo OCR
/// (ex.: "Erol de Llectrke"), começam com uma palavra com "E" seguida de
/// "de"/"from". (Não basta ter "de": nomes de treinador em português
/// também têm, como "Pesquisa de Professores" e "Castelo do N".)
final RegExp _linhaDeEvolucao = RegExp(
  r'^e\S{2,7}\s+(de|from)\s|megaevolu|mega evolu|^a forma\b',
  caseSensitive: false,
);

/// O "ex" das cartas ex é um logo estilizado, e o OCR costuma lê-lo como
/// "eX", "EX", "@X", "CX", "€X" ou "eK" – às vezes grudado no nome
/// ("Tatsugiri@X"). Tudo isso vira " ex".
String _normalizarSufixoEx(String nome) {
  return nome
      // Separado por espaço: "Mega Manectric eX" / "Charizard CX".
      .replaceFirst(RegExp(r'\s+[eEcC@€][xXkK]$'), ' ex')
      // Grudado no nome: só com X/K maiúsculo ("Tatsugiri@X"), para não
      // estragar nomes que terminam com essas letras.
      .replaceFirst(RegExp(r'(?<=[a-zà-ÿ])[eEcC@€][XK]$'), ' ex')
      .replaceFirst(RegExp(r'\s+[xX]$'), ' ex');
}

/// Tira "HP 330", números soltos e símbolos; devolve null se não sobrar nome.
String? _limparNome(String texto) {
  var nome = texto.trim();
  if (_palavrasDoCabecalho.hasMatch(nome)) return null;
  if (_linhaDeEvolucao.hasMatch(nome)) return null;

  nome = nome
      .replaceAll(RegExp(r'\s*(HP|PS)\s*\d+.*$', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s*\d+\s*(HP|PS)?\s*$', caseSensitive: false), '')
      .replaceAll(RegExp(r"[^A-Za-zÀ-ÿ0-9@€' .:\-]"), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  nome = _normalizarSufixoEx(nome).replaceAll(RegExp('[@€]'), '').trim();

  final letras = nome.replaceAll(RegExp(r'[^A-Za-zÀ-ÿ]'), '');
  return letras.length >= 3 ? nome : null;
}

/// Diz se o nome lido pelo OCR (com possíveis erros de letra) "bate" com o
/// nome da carta do catálogo. Compara pares de letras (coeficiente de Dice)
/// e aceita a partir de 70% de semelhança.
/// Ex.: "Mega Manectric eK" x "Mega Manectric ex" → sim.
bool nomesParecidos(String lido, String doCatalogo) {
  String simples(String s) =>
      nomeBaseParaBusca(s).toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  final a = simples(lido);
  final b = simples(doCatalogo);
  if (a.length < 3 || b.length < 3) return false;
  if (a == b || a.contains(b) || b.contains(a)) return true;

  List<String> pares(String s) =>
      [for (var i = 0; i < s.length - 1; i++) s.substring(i, i + 2)];
  final paresA = pares(a);
  final restantes = pares(b);
  var emComum = 0;
  for (final par in paresA) {
    if (restantes.remove(par)) emComum++;
  }
  final semelhanca = 2 * emComum / (paresA.length + b.length - 1);
  return semelhanca >= 0.7;
}

/// Quanto o código da coleção lido no rodapé ("GPAL", "SYn", "u MEGeN")
/// combina com o código oficial ("PAL", "SVI", "MEG"): o tamanho do maior
/// trecho em comum, depois de corrigir letras que o OCR confunde
/// (l/1/| → I, Y → V, 0 → O, 6 → G, 5 → S). 0 = nada em comum.
int semelhancaDeCodigo(String lido, String oficial) {
  String normalizar(String s) => s
      .toUpperCase()
      .replaceAll(RegExp('[1|L]'), 'I')
      .replaceAll('Y', 'V')
      .replaceAll('0', 'O')
      .replaceAll('6', 'G')
      .replaceAll('5', 'S')
      .replaceAll(RegExp('[^A-Z]'), '');
  final a = normalizar(lido);
  final b = normalizar(oficial);
  var maior = 0;
  for (var i = 0; i < b.length; i++) {
    for (var j = i + 1; j <= b.length; j++) {
      if (j - i > maior && a.contains(b.substring(i, j))) maior = j - i;
    }
  }
  return maior;
}

/// Nome sem os sufixos de mecânica (ex, EX, GX, V, VMAX, VSTAR), usado na
/// busca por nome: o catálogo acha "Mega Manectric ex" buscando
/// "Mega Manectric", mesmo que o OCR tenha errado o sufixo.
String nomeBaseParaBusca(String nome) {
  return nome
      .replaceFirst(
        RegExp(r'\s+(ex|gx|v|vmax|vstar|v-union|break|lv\.? ?x)$',
            caseSensitive: false),
        '',
      )
      // "ex" grudado no nome ("Charizardex"), como o OCR às vezes lê.
      .replaceFirst(RegExp(r'(?<=[a-z]{4})ex$'), '')
      .trim();
}
