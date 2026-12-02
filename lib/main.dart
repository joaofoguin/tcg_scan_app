import 'package:flutter/material.dart';

import 'screens/colecao_screen.dart';
import 'theme/pokedex_tema.dart';

/// Card Scanner TCG
/// App para catalogar uma coleção de cartas de Pokémon TCG:
/// o usuário fotografa cada carta com a câmera (ou busca no catálogo),
/// separa entre "Minha coleção" e "Quero" (lista de desejos) e
/// compartilha as listas com amigos para combinar trocas.
/// O visual é inspirado em uma Pokédex.
void main() {
  runApp(const CardScannerApp());
}

class CardScannerApp extends StatelessWidget {
  const CardScannerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Card Scanner TCG',
      debugShowCheckedModeBanner: false,
      theme: criarTemaPokedex(),
      home: const ColecaoScreen(),
    );
  }
}
