import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/imagem_offline_service.dart';
import '../utils/tipos_carta.dart';

/// Mostra a imagem oficial da carta.
///
/// - Se a imagem já foi salva no aparelho (SharedPreferences), usa a cópia
///   salva: aparece na hora e funciona sem internet.
/// - Senão, baixa pela internet. Com [guardarOffline], também salva a
///   imagem para as próximas vezes (usado nas cartas da coleção).
/// - Na alta qualidade (tela de detalhes), tenta a versão grande pela
///   internet e, sem conexão, mostra a cópia salva.
/// - Sem imagem nenhuma, mostra um fundo com a cor e o ícone do tipo.
class FotoCarta extends StatefulWidget {
  final String? imagemUrl;
  final String tipo;
  final double tamanhoIcone;
  final bool altaQualidade;
  final bool guardarOffline;

  const FotoCarta({
    super.key,
    required this.imagemUrl,
    required this.tipo,
    this.tamanhoIcone = 48,
    this.altaQualidade = false,
    this.guardarOffline = false,
  });

  @override
  State<FotoCarta> createState() => _FotoCartaState();
}

class _FotoCartaState extends State<FotoCarta> {
  Future<Uint8List?>? _imagemSalva;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void didUpdateWidget(FotoCarta antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.imagemUrl != widget.imagemUrl) _carregar();
  }

  void _carregar() {
    final url = widget.imagemUrl;
    if (url == null) {
      _imagemSalva = null;
      return;
    }
    _imagemSalva = widget.guardarOffline
        ? ImagemOfflineService.obter(url) // salva, se ainda não estiver salva
        : ImagemOfflineService.carregarSalva(url); // só lê o que já existe
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.imagemUrl;
    if (url == null) return _semImagem();

    return FutureBuilder<Uint8List?>(
      future: _imagemSalva,
      builder: (context, salva) {
        final bytes = salva.data;
        final copiaSalva = bytes == null
            ? null
            : Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);

        // Grade/listas: a cópia salva basta (rápida e offline).
        if (!widget.altaQualidade && copiaSalva != null) return copiaSalva;
        // Ainda lendo a cópia salva: espera um instante.
        if (salva.connectionState != ConnectionState.done) {
          return _carregando(null);
        }

        final qualidade = widget.altaQualidade ? 'high' : 'low';
        return Image.network(
          '$url/$qualidade.webp',
          fit: BoxFit.cover,
          // Enquanto baixa a versão da internet, mostra a cópia salva
          // (se houver) ou um indicador de carregamento.
          loadingBuilder: (context, filho, progresso) =>
              progresso == null ? filho : _carregando(copiaSalva),
          // Sem internet: mostra a cópia salva, ou o ícone do tipo.
          errorBuilder: (context, erro, stack) => copiaSalva ?? _semImagem(),
        );
      },
    );
  }

  Widget _carregando(Widget? fundo) {
    return Stack(
      fit: StackFit.expand,
      children: [
        fundo ?? _semImagem(),
        if (fundo == null)
          const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ],
    );
  }

  Widget _semImagem() {
    final cor = corDoTipo(widget.tipo);
    return Container(
      color: cor.withValues(alpha: 0.15),
      alignment: Alignment.center,
      child:
          Icon(iconeDoTipo(widget.tipo), size: widget.tamanhoIcone, color: cor),
    );
  }
}
