import 'dart:io';

import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/carta.dart';

/// Recursos para "sair" do app: compartilhar pelo menu do sistema
/// (WhatsApp, Instagram, e-mail...) e abrir links no navegador.
class CompartilharService {
  /// Compartilha uma carta com a foto e uma mensagem pronta.
  Future<void> compartilharCarta(Carta carta) async {
    final numero = carta.numero.isNotEmpty ? ' (${carta.numero})' : '';
    final abertura = carta.status == StatusCarta.tenho
        ? 'Olha essa carta da minha coleção! 🃏'
        : 'Estou procurando essa carta! Alguém tem pra troca? 🔄';

    final textoBase = '$abertura\n'
        '${carta.nome}$numero\n'
        'Coleção: ${carta.colecao.isEmpty ? '-' : carta.colecao}\n'
        'Tipo: ${carta.tipo} · ${carta.raridade}\n\n'
        'Enviado pelo Card Scanner TCG';

    // Só anexa a foto se o arquivo ainda existir no aparelho.
    final temFoto = carta.fotoPath != null && File(carta.fotoPath!).existsSync();

    // Sem foto própria, manda o link da imagem oficial do catálogo.
    final texto = (!temFoto && carta.imagemUrl != null)
        ? '$textoBase\n\nImagem: ${carta.imagemUrl}/high.png'
        : textoBase;

    await SharePlus.instance.share(
      ShareParams(
        text: texto,
        files: temFoto ? [XFile(carta.fotoPath!)] : null,
      ),
    );
  }

  /// Compartilha a lista de cartas desejadas, para pedir trocas.
  Future<void> compartilharListaDeDesejos(List<Carta> desejadas) async {
    final linhas = desejadas.map((c) => '• ${c.nome} ${_detalhe(c)}').join('\n');
    final texto = '🔎 Minha lista de desejos – Pokémon TCG\n\n'
        '$linhas\n\n'
        'Alguém tem alguma pra troca?';
    await SharePlus.instance.share(ShareParams(text: texto));
  }

  /// Compartilha as cartas repetidas (quantidade > 1), disponíveis para troca.
  Future<void> compartilharRepetidas(List<Carta> repetidas) async {
    final linhas = repetidas
        .map((c) => '• ${c.nome} ${_detalhe(c)} – sobram ${c.quantidade - 1}')
        .join('\n');
    final texto = '🔄 Minhas cartas repetidas para troca – Pokémon TCG\n\n'
        '$linhas\n\n'
        'Tem interesse em alguma? Me chama!';
    await SharePlus.instance.share(ShareParams(text: texto));
  }

  /// Abre o navegador com uma pesquisa do preço da carta.
  /// Devolve false se não houver app capaz de abrir o link.
  Future<bool> pesquisarPreco(Carta carta) {
    final busca = '${carta.nome} ${carta.numero} pokemon tcg preço';
    final uri = Uri.https('www.google.com', '/search', {'q': busca.trim()});
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  String _detalhe(Carta c) {
    final partes = [c.colecao, c.numero].where((p) => p.isNotEmpty).join(' ');
    return partes.isEmpty ? '' : '($partes)';
  }
}
