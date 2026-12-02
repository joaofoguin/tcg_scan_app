import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:card_scanner_tcg/main.dart';
import 'package:card_scanner_tcg/models/carta.dart';
import 'package:card_scanner_tcg/utils/tipos_carta.dart';

void main() {
  testWidgets('Coleção vazia mostra mensagem inicial', (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const CardScannerApp());
    await tester.pumpAndSettle();

    expect(find.text('Card Scanner TCG'), findsOneWidget);
    expect(find.textContaining('Sua coleção está vazia'), findsOneWidget);
  });

  test('Carta vinda do catálogo sobrevive ao JSON', () {
    final carta = Carta(
      id: '1',
      nome: 'Charizard ex',
      numero: '006/165',
      colecao: '151',
      tipo: 'Fogo',
      raridade: 'Ultra Rara',
      quantidade: 1,
      status: StatusCarta.quero,
      imagemUrl: 'https://assets.tcgdex.net/en/sv/sv03.5/006',
      catalogoId: 'sv03.5-006',
      criadaEm: DateTime(2026, 12, 1),
    );
    final copia = Carta.fromJson(carta.toJson());
    expect(copia.catalogoId, 'sv03.5-006');
    expect(copia.imagemUrl, carta.imagemUrl);
    expect(copia.status, StatusCarta.quero);
  });

  test('Tradução de tipo e raridade do catálogo', () {
    expect(traduzirTipo('Fire', 'Pokemon'), 'Fogo');
    expect(traduzirTipo(null, 'Trainer'), 'Treinador');
    expect(traduzirRaridade('Holo Rare'), 'Rara Holo');
    expect(traduzirRaridade('Double rare'), 'Ultra Rara');
    expect(traduzirRaridade('Hyper rare'), 'Rara Secreta');
  });
}
