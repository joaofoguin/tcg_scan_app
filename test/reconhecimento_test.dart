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

  test('Sem texto: não inventa dados', () {
    final dados = interpretarTextoDaCarta(const []);
    expect(dados.leuAlgo, isFalse);
  });
}
