import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/carta.dart';

/// Guarda a coleção no aparelho usando SharedPreferences.
/// A lista inteira de cartas é convertida para JSON e salva em uma
/// única chave, assim ela continua lá quando o app é fechado e aberto.
class ArmazenamentoService {
  static const String _chaveCartas = 'cartas_colecao';
  static const String _chaveOrdem = 'ordem_da_colecao';

  /// Ordenação escolhida na tela da coleção (lembrada entre aberturas).
  Future<String?> carregarOrdem() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_chaveOrdem);
  }

  Future<void> salvarOrdem(String ordem) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_chaveOrdem, ordem);
  }

  /// Lê todas as cartas salvas. Se ainda não houver nada, devolve lista vazia.
  Future<List<Carta>> carregarCartas() async {
    final prefs = await SharedPreferences.getInstance();
    final String? textoJson = prefs.getString(_chaveCartas);
    if (textoJson == null) return [];

    final List<dynamic> lista = jsonDecode(textoJson) as List<dynamic>;
    return lista
        .map((item) => Carta.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  /// Salva a lista completa de cartas.
  Future<void> salvarCartas(List<Carta> cartas) async {
    final prefs = await SharedPreferences.getInstance();
    final textoJson = jsonEncode(cartas.map((c) => c.toJson()).toList());
    await prefs.setString(_chaveCartas, textoJson);
  }

  /// Adiciona uma carta nova ou substitui uma existente (mesmo id).
  Future<void> salvarCarta(Carta carta) async {
    final cartas = await carregarCartas();
    final indice = cartas.indexWhere((c) => c.id == carta.id);
    if (indice >= 0) {
      cartas[indice] = carta;
    } else {
      cartas.add(carta);
    }
    await salvarCartas(cartas);
  }

  /// Remove a carta com o id informado.
  Future<void> excluirCarta(String id) async {
    final cartas = await carregarCartas();
    cartas.removeWhere((c) => c.id == id);
    await salvarCartas(cartas);
  }
}
