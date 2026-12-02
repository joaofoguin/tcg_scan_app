import 'package:flutter/material.dart';

import 'screens/colecao_screen.dart';

/// Card Scanner TCG
/// App para catalogar uma coleção de cartas de Pokémon TCG:
/// o usuário fotografa cada carta com a câmera, separa entre
/// "Minha coleção" e "Quero" (lista de desejos) e compartilha
/// as listas com amigos para combinar trocas.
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
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFE3350D)),
        useMaterial3: true,
      ),
      home: const ColecaoScreen(),
    );
  }
}
