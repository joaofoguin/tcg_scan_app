import 'package:flutter/material.dart';

import '../utils/tipos_carta.dart';

/// Mostra a imagem oficial da carta (vinda do catálogo pela internet).
/// Sem imagem, ou sem internet, mostra um fundo com a cor e o ícone do tipo.
class FotoCarta extends StatelessWidget {
  final String? imagemUrl;
  final String tipo;
  final double tamanhoIcone;
  final bool altaQualidade;

  const FotoCarta({
    super.key,
    required this.imagemUrl,
    required this.tipo,
    this.tamanhoIcone = 48,
    this.altaQualidade = false,
  });

  @override
  Widget build(BuildContext context) {
    if (imagemUrl == null) return _semImagem();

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
            _semImagem(),
            const Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ],
        );
      },
      // Sem internet: volta para o fundo com o ícone do tipo.
      errorBuilder: (context, erro, stack) => _semImagem(),
    );
  }

  Widget _semImagem() {
    final cor = corDoTipo(tipo);
    return Container(
      color: cor.withValues(alpha: 0.15),
      alignment: Alignment.center,
      child: Icon(iconeDoTipo(tipo), size: tamanhoIcone, color: cor),
    );
  }
}
