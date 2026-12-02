import 'package:flutter/material.dart';

/// Cores e tema do app, inspirados no visual de uma Pokédex:
/// corpo vermelho, lente azul, LEDs coloridos e telas escuras.
class CoresPokedex {
  static const vermelho = Color(0xFFDC0A2D);
  static const vermelhoEscuro = Color(0xFFA8071F);
  static const azulLente = Color(0xFF30A7D7);
  static const carcaca = Color(0xFF212121); // contornos e bordas
  static const moldura = Color(0xFFDEDEDE); // moldura cinza da tela
  static const painel = Color(0xFFF4F4F4); // fundo claro do conteúdo
  static const telaLcd = Color(0xFF1C2620); // tela escura de dados
  static const textoLcd = Color(0xFF7CF29A); // texto verde da tela
  static const ledAmarelo = Color(0xFFFFCB05);
  static const ledVerde = Color(0xFF4DC14D);
}

/// Fonte monoespaçada usada nos números (#006, contadores).
const String fonteMono = 'monospace';

ThemeData criarTemaPokedex() {
  final esquema = ColorScheme.fromSeed(
    seedColor: CoresPokedex.vermelho,
    primary: CoresPokedex.vermelho,
    secondary: CoresPokedex.azulLente,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    scaffoldBackgroundColor: CoresPokedex.vermelho,
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: CoresPokedex.azulLente,
      foregroundColor: Colors.white,
      shape: StadiumBorder(
        side: BorderSide(color: CoresPokedex.carcaca, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: CoresPokedex.vermelho,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: CoresPokedex.carcaca,
        side: const BorderSide(color: CoresPokedex.carcaca, width: 1.5),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: CoresPokedex.carcaca,
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: Colors.white,
      unselectedLabelColor: Colors.white70,
      indicatorColor: Colors.white,
      dividerColor: Colors.transparent,
    ),
  );
}
