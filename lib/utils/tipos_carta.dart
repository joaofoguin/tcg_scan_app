import 'package:flutter/material.dart';

/// Tipos de carta usados no formulário.
const List<String> tiposDeCarta = [
  'Planta',
  'Fogo',
  'Água',
  'Elétrico',
  'Psíquico',
  'Lutador',
  'Escuridão',
  'Metal',
  'Dragão',
  'Fada',
  'Incolor',
  'Treinador',
  'Energia',
];

/// Traduz o tipo que vem do catálogo (em inglês) para os nossos tipos.
/// Cartas de Treinador e Energia não têm tipo, só categoria.
String traduzirTipo(String? tipoIngles, String? categoria) {
  if (categoria == 'Trainer') return 'Treinador';
  if (categoria == 'Energy') return 'Energia';
  return _tiposEmIngles[tipoIngles] ?? 'Incolor';
}

/// Tipo em português → inglês, para filtrar a busca no catálogo
/// ("Fogo" → "Fire"). Null para Treinador/Energia (são categorias).
String? tipoEmIngles(String tipo) {
  for (final par in _tiposEmIngles.entries) {
    if (par.value == tipo) return par.key;
  }
  return null;
}

/// Tipos de Pokémon (sem Treinador e Energia), para os filtros.
List<String> get tiposDePokemon =>
    tiposDeCarta.where((t) => t != 'Treinador' && t != 'Energia').toList();

const Map<String, String> _tiposEmIngles = {
  'Grass': 'Planta',
  'Fire': 'Fogo',
  'Water': 'Água',
  'Lightning': 'Elétrico',
  'Psychic': 'Psíquico',
  'Fighting': 'Lutador',
  'Darkness': 'Escuridão',
  'Metal': 'Metal',
  'Dragon': 'Dragão',
  'Fairy': 'Fada',
  'Colorless': 'Incolor',
};

/// Agrupa as várias raridades do catálogo nas raridades do formulário.
String traduzirRaridade(String? raridadeIngles) {
  final r = (raridadeIngles ?? '').toLowerCase();
  if (r.isEmpty || r == 'none') return 'Comum';
  if (r == 'common') return 'Comum';
  if (r == 'uncommon') return 'Incomum';
  if (r == 'rare') return 'Rara';
  if (r == 'promo') return 'Promo';
  if (r.contains('secret') || r.contains('hyper')) return 'Rara Secreta';
  if (r == 'holo rare' || r == 'rare holo' || r.contains('lv.x')) {
    return 'Rara Holo';
  }
  return 'Ultra Rara'; // ex, V, VMAX, ilustração especial, etc.
}

/// Raridades usadas no formulário.
const List<String> raridades = [
  'Comum',
  'Incomum',
  'Rara',
  'Rara Holo',
  'Ultra Rara',
  'Rara Secreta',
  'Promo',
];

/// Cor que representa cada tipo (usada em chips e no fundo das cartas sem foto).
Color corDoTipo(String tipo) {
  switch (tipo) {
    case 'Planta':
      return const Color(0xFF4CAF50);
    case 'Fogo':
      return const Color(0xFFE53935);
    case 'Água':
      return const Color(0xFF1E88E5);
    case 'Elétrico':
      return const Color(0xFFFBC02D);
    case 'Psíquico':
      return const Color(0xFF8E24AA);
    case 'Lutador':
      return const Color(0xFF8D6E63);
    case 'Escuridão':
      return const Color(0xFF37474F);
    case 'Metal':
      return const Color(0xFF78909C);
    case 'Dragão':
      return const Color(0xFFC0A000);
    case 'Fada':
      return const Color(0xFFEC407A);
    case 'Treinador':
      return const Color(0xFF00897B);
    case 'Energia':
      return const Color(0xFFFF7043);
    default:
      return const Color(0xFF9E9E9E);
  }
}

/// Ícone que representa cada tipo.
IconData iconeDoTipo(String tipo) {
  switch (tipo) {
    case 'Planta':
      return Icons.eco;
    case 'Fogo':
      return Icons.local_fire_department;
    case 'Água':
      return Icons.water_drop;
    case 'Elétrico':
      return Icons.bolt;
    case 'Psíquico':
      return Icons.visibility;
    case 'Lutador':
      return Icons.sports_mma;
    case 'Escuridão':
      return Icons.dark_mode;
    case 'Metal':
      return Icons.shield;
    case 'Dragão':
      return Icons.whatshot;
    case 'Fada':
      return Icons.auto_awesome;
    case 'Treinador':
      return Icons.person;
    case 'Energia':
      return Icons.flash_on;
    default:
      return Icons.star;
  }
}
