import 'package:flutter_test/flutter_test.dart';

import 'package:card_scanner_tcg/services/reconhecimento_service.dart';

/// Simula o texto que o ML Kit devolve ao ler cartas reais.
void main() {
  test('Pokémon ex: lê nome no topo e número embaixo', () {
    final dados = interpretarTextoDaCarta(const [
      LinhaLida('Stage 2', topo: 10, altura: 12),
      LinhaLida('Charizard ex', topo: 18, altura: 30),
      LinhaLida('HP330', topo: 20, altura: 24),
      LinhaLida('Evolves from Charmeleon', topo: 42, altura: 10),
      LinhaLida('Brave Wing 60+', topo: 520, altura: 14),
      LinhaLida('Explosive Vortex 330', topo: 600, altura: 14),
      LinhaLida('Illus. PLANETA Mochizuki', topo: 850, altura: 9),
      LinhaLida('006/165 *', topo: 862, altura: 9),
    ]);

    expect(dados.nome, 'Charizard ex');
    expect(dados.numeroLocal, '006');
    expect(dados.totalColecao, '165');
    expect(dados.numeroCompleto, '006/165');
  });

  test('Corrige O e l confundidos com 0 e 1 no número', () {
    final dados = interpretarTextoDaCarta(const [
      LinhaLida('Pikachu', topo: 20, altura: 28),
      LinhaLida('O25/l65', topo: 860, altura: 9),
    ]);
    expect(dados.numeroCompleto, '025/165');
  });

  test('Tira o HP grudado no nome', () {
    final dados = interpretarTextoDaCarta(const [
      LinhaLida('BASIC', topo: 10, altura: 10),
      LinhaLida('Pikachu 60 HP', topo: 18, altura: 28),
      LinhaLida('Gnaw 10', topo: 500, altura: 14),
    ]);
    expect(dados.nome, 'Pikachu');
    expect(dados.numeroLocal, isNull);
  });

  test('Número de Trainer Gallery com prefixo (TG05/TG30)', () {
    final dados = interpretarTextoDaCarta(const [
      LinhaLida('Pikachu', topo: 20, altura: 28),
      LinhaLida('TG05/TG30', topo: 860, altura: 9),
    ]);
    expect(dados.numeroLocal, 'TG05');
    expect(dados.totalColecao, 'TG30');
  });

  test('Carta ex: ignora a linha de evolução lida com erro', () {
    final dados = interpretarTextoDaCarta(const [
      LinhaLida('ESTÁGIO 1', topo: 10, altura: 10),
      LinhaLida('Erol de Llectrke', topo: 30, altura: 12),
      LinhaLida('A forma Megaevoluída de Manectric', topo: 34, altura: 10),
      LinhaLida('Raio de Clarão 120', topo: 500, altura: 14),
    ]);
    expect(dados.nome, isNull); // melhor nenhum nome do que um errado
  });

  test('Carta ex: o logo "ex" lido como lixo vira " ex"', () {
    String? nomeDe(String texto) => interpretarTextoDaCarta([
          LinhaLida(texto, topo: 20, altura: 30),
        ]).nome;

    expect(nomeDe('Mega Manectric eX'), 'Mega Manectric ex');
    expect(nomeDe('Charizard @X'), 'Charizard ex');
    expect(nomeDe('Tatsugiri@X'), 'Tatsugiri ex');
    expect(nomeDe('Mewtwo EX'), 'Mewtwo ex');
    expect(nomeDe('Pikachu'), 'Pikachu');
  });

  test('Nome base para busca tira o sufixo de mecânica', () {
    expect(nomeBaseParaBusca('Mega Manectric ex'), 'Mega Manectric');
    expect(nomeBaseParaBusca('Charizard VMAX'), 'Charizard');
    expect(nomeBaseParaBusca('Pikachu'), 'Pikachu');
    expect(nomeBaseParaBusca('Charizardex'), 'Charizard'); // "ex" grudado
  });

  test('Nomes parecidos tolera erros de leitura, mas não troca a carta', () {
    expect(nomesParecidos('Mega Manectric eK', 'Mega Manectric ex'), isTrue);
    expect(nomesParecidos('Charizrd ex', 'Charizard ex'), isTrue);
    expect(nomesParecidos('Pikachu', 'Pikachu ex'), isTrue);
    expect(nomesParecidos('Charizard ex', 'Blastoise ex'), isFalse);
    expect(nomesParecidos('Tinkatuff', 'Tinkaton'), isFalse);
  });

  // Leituras reais do ML Kit (diagnóstico no emulador) de treinadores.
  group('Cartas de treinador', () {
    test('Item com subtítulo maior que o nome (Earthen Vessel)', () {
      final dados = interpretarTextoDaCarta(const [
        LinhaLida('Item', topo: 243, altura: 23),
        LinhaLida('Earthen Vessel', topo: 281, altura: 42),
        LinhaLida('TRAINER', topo: 254, altura: 26),
        LinhaLida('LAncient', topo: 359, altura: 44),
        LinhaLida('Search your deck for up to 2 Basic Energy cards, reveal',
            topo: 802, altura: 49),
        LinhaLida('aPARN 163/182', topo: 987, altura: 30),
      ]);
      expect(dados.nome, 'Earthen Vessel');
      expect(dados.numeroCompleto, '163/182');
      expect(dados.codigoColecaoLido, 'aPARN');
    });

    test('"Item" lido como "Jtem" não vira nome (Bola de Ninho)', () {
      final dados = interpretarTextoDaCarta(const [
        LinhaLida('Jtem', topo: 245, altura: 20),
        LinhaLida('Bola de Ninho', topo: 281, altura: 41),
        LinhaLida('TREINADOR', topo: 250, altura: 34),
        LinhaLida('GSVin 181/198', topo: 987, altura: 30),
      ]);
      expect(dados.nome, 'Bola de Ninho');
      expect(dados.codigoColecaoLido, 'GSVin');
    });

    test('Nomes em português com "de"/"do" não são descartados', () {
      String? nomeDe(String texto) => interpretarTextoDaCarta([
            const LinhaLida('Apoiador', topo: 243, altura: 27),
            LinhaLida(texto, topo: 280, altura: 50),
            const LinhaLida('Prof Arka', topo: 313, altura: 21),
            const LinhaLida('SYi 189/198 *', topo: 989, altura: 28),
          ]).nome;
      expect(nomeDe('Pesquisa de Professores'), 'Pesquisa de Professores');
      expect(nomeDe('Castelo do N'), 'Castelo do N');
      expect(nomeDe('Ordem da Chefia'), 'Ordem da Chefia');
    });
  });

  test('Código da coleção lido com erros combina com o oficial', () {
    expect(semelhancaDeCodigo('GPAL', 'PAL'), 3);
    expect(semelhancaDeCodigo('u MEGeN', 'MEG'), 3);
    expect(semelhancaDeCodigo('SYn', 'SVI'), 2); // Y lido no lugar de V
    expect(semelhancaDeCodigo('a SVla', 'SVI'), 3); // l lido no lugar de I
    expect(semelhancaDeCodigo('GSVin', 'CRE'), 0);
    expect(semelhancaDeCodigo('D MEGr', 'G1'), 1);
  });

  test('Sem texto: não inventa dados', () {
    final dados = interpretarTextoDaCarta(const []);
    expect(dados.leuAlgo, isFalse);
  });
}
