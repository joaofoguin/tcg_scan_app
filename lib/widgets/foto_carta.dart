import 'dart:io';

import 'package:flutter/material.dart';

import '../utils/tipos_carta.dart';

/// Mostra a imagem da carta, nesta ordem de preferência:
/// 1. a foto tirada pelo usuário (arquivo no aparelho);
/// 2. a imagem oficial do catálogo (internet);
/// 3. um fundo com a cor e o ícone do tipo da carta.
class FotoCarta extends StatelessWidget {
  final String? caminho;
  final String? imagemUrl;
  final String tipo;
  final double tamanhoIcone;
  final bool altaQualidade;

  const FotoCarta({
    super.key,
    required this.caminho,
    required this.tipo,
    this.imagemUrl,
    this.tamanhoIcone = 48,
    this.altaQualidade = false,
  });

  @override
  Widget build(BuildContext context) {
    if (caminho != null && File(caminho!).existsSync()) {
      return Image.file(
        File(caminho!),
        fit: BoxFit.cover,
        errorBuilder: (context, erro, stack) => _semFoto(),
      );
    }

    if (imagemUrl != null) {
      final qualidade = altaQualidade ? 'high' : 'low';
      return Image.network(
        '$imagemUrl/$qualidade.webp',
        fit: BoxFit.cover,
        // Enquanto baixa a imagem, mostra um indicador de carregamento.
        loadingBuilder: (context, filho, progresso) {
          if (progresso == null) return filho;
          return Stack(
            fit: StackFit.expand,
            children: [
              _semFoto(),
              const Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          );
        },
        // Sem internet: volta para o fundo com o ícone do tipo.
        errorBuilder: (context, erro, stack) => _semFoto(),
      );
    }

    return _semFoto();
  }

  Widget _semFoto() {
    final cor = corDoTipo(tipo);
    return Container(
      color: cor.withValues(alpha: 0.15),
      alignment: Alignment.center,
      child: Icon(iconeDoTipo(tipo), size: tamanhoIcone, color: cor),
    );
  }
}
