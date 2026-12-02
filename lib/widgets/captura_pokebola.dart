import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'foto_carta.dart';

/// Mostra, por cima da tela, a animação de "captura" da carta:
///
/// 1. a Pokébola é arremessada e se abre no meio da tela;
/// 2. a carta vira luz vermelha e é sugada para dentro dela;
/// 3. a bola fecha, cai e quica no chão;
/// 4. balança 3 vezes, com o botão do meio piscando;
/// 5. "clique!" – estrelinhas saem da bola e aparece "Gotcha!".
///
/// É só uma mensagem temporária: some sozinha (ou com um toque).
/// O Future termina quando a animação acaba.
Future<void> mostrarCapturaDaCarta(
  BuildContext context, {
  required String? imagemUrl,
  required String tipo,
}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  final terminou = Completer<void>();
  late final OverlayEntry entrada;
  entrada = OverlayEntry(
    builder: (_) => _AnimacaoDeCaptura(
      imagemUrl: imagemUrl,
      tipo: tipo,
      aoTerminar: () {
        entrada.remove();
        if (!terminou.isCompleted) terminou.complete();
      },
    ),
  );
  overlay.insert(entrada);
  return terminou.future;
}

class _AnimacaoDeCaptura extends StatefulWidget {
  final String? imagemUrl;
  final String tipo;
  final VoidCallback aoTerminar;

  const _AnimacaoDeCaptura({
    required this.imagemUrl,
    required this.tipo,
    required this.aoTerminar,
  });

  @override
  State<_AnimacaoDeCaptura> createState() => _AnimacaoDeCapturaState();
}

class _AnimacaoDeCapturaState extends State<_AnimacaoDeCaptura>
    with SingleTickerProviderStateMixin {
  // Duração total da cena. Cada etapa usa um trecho (0.0 a 1.0) dela.
  late final AnimationController _tempo = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5000),
  );

  bool _vibrouNoClique = false;

  @override
  void initState() {
    super.initState();
    _tempo.addListener(_vibrarNosMomentos);
    _tempo.forward().whenComplete(widget.aoTerminar);
  }

  /// Vibrações curtas nos balanços e mais forte no "clique" da captura.
  void _vibrarNosMomentos() {
    if (!_vibrouNoClique && _tempo.value >= _clique) {
      _vibrouNoClique = true;
      HapticFeedback.heavyImpact();
    }
  }

  @override
  void dispose() {
    _tempo.dispose();
    super.dispose();
  }

  // Momentos da cena (frações da duração total).
  // A carta fica ~1 s à vista enquanto a bola voa até ela.
  static const _fimArremesso = 0.20;
  static const _fimSugada = 0.33;
  static const _fimQueda = 0.41;
  static const _balancos = [(0.45, 0.54), (0.58, 0.67), (0.71, 0.80)];
  static const _clique = 0.84;
  static const _inicioSaida = 0.94;

  /// Progresso (0 a 1) dentro do trecho [inicio, fim] da cena.
  double _trecho(double inicio, double fim, [Curve curva = Curves.linear]) {
    final t = ((_tempo.value - inicio) / (fim - inicio)).clamp(0.0, 1.0);
    return curva.transform(t);
  }

  @override
  Widget build(BuildContext context) {
    final tela = MediaQuery.sizeOf(context);
    final tamanhoBola = math.min(tela.width * 0.42, 180.0);
    // A bola "pousa" um pouco abaixo do centro, como na imagem de referência.
    final centroBola = Offset(tela.width / 2, tela.height * 0.6);

    // Material transparente: o overlay fica fora do Material das telas, e
    // sem ele os textos aparecem com o sublinhado amarelo de depuração.
    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        // Um toque fecha antes do fim (não há botões).
        onTap: () {
          _tempo.stop();
          widget.aoTerminar();
        },
        child: AnimatedBuilder(
          animation: _tempo,
          builder: (context, _) {
            final opacidadeGeral = 1 - _trecho(_inicioSaida, 1.0);
            return Opacity(
              opacity: opacidadeGeral,
              child: Stack(
                children: [
                  // Fundo escurecido.
                  Positioned.fill(
                    child: ColoredBox(
                      color: Colors.black
                          .withValues(alpha: 0.6 * _trecho(0, 0.06)),
                    ),
                  ),
                  _construirCarta(tela, centroBola, tamanhoBola),
                  _construirFeixe(centroBola, tamanhoBola),
                  _construirBola(tela, centroBola, tamanhoBola),
                  _construirEstrelas(centroBola, tamanhoBola),
                  _construirGotcha(tela, centroBola, tamanhoBola),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// A carta aparece no centro e, ao ser capturada, fica vermelha e é
  /// sugada (encolhe e desce) para dentro da bola aberta.
  Widget _construirCarta(Size tela, Offset centroBola, double tamanhoBola) {
    final aparecer = _trecho(0, 0.08, Curves.easeOutBack);
    final sugar = _trecho(_fimArremesso, _fimSugada, Curves.easeInCubic);
    if (sugar >= 1) return const SizedBox.shrink();

    final largura = math.min(tela.width * 0.5, 220.0);
    final altura = largura * 88 / 63;
    final centroInicial = Offset(tela.width / 2, tela.height * 0.32);
    final centro = Offset.lerp(centroInicial, centroBola, sugar)!;
    final escala = (0.85 + 0.15 * aparecer) * (1 - sugar * 0.97);

    return Positioned(
      left: centro.dx - largura / 2,
      top: centro.dy - altura / 2,
      width: largura,
      height: altura,
      child: Transform.scale(
        scale: escala,
        child: Opacity(
          opacity: aparecer.clamp(0.0, 1.0),
          child: ColorFiltered(
            // A carta vira energia vermelha enquanto é sugada.
            colorFilter: ColorFilter.mode(
              const Color(0xFFFF3B30).withValues(alpha: sugar * 0.9),
              BlendMode.srcATop,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFFF3B30).withValues(alpha: sugar),
                    blurRadius: 30 * sugar,
                    spreadRadius: 6 * sugar,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: FotoCarta(
                  imagemUrl: widget.imagemUrl,
                  tipo: widget.tipo,
                  altaQualidade: true,
                  tamanhoIcone: 72,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Clarão vermelho que sai da bola aberta enquanto a carta é sugada.
  Widget _construirFeixe(Offset centroBola, double tamanhoBola) {
    final intensidade =
        math.sin(_trecho(_fimArremesso - 0.02, _fimSugada + 0.02) * math.pi);
    if (intensidade <= 0) return const SizedBox.shrink();
    final raio = tamanhoBola * 1.3;
    return Positioned(
      left: centroBola.dx - raio,
      top: centroBola.dy - raio * 1.2,
      width: raio * 2,
      height: raio * 2,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                Colors.white.withValues(alpha: 0.9 * intensidade),
                const Color(0xFFFF3B30).withValues(alpha: 0.6 * intensidade),
                Colors.transparent,
              ],
              stops: const [0.0, 0.35, 1.0],
            ),
          ),
        ),
      ),
    );
  }

  /// A Pokébola: arremesso em arco girando, abre, fecha, cai, quica e
  /// balança 3 vezes antes de "clicar".
  Widget _construirBola(Size tela, Offset centroBola, double tamanhoBola) {
    // Arremesso: vem de baixo à direita, em arco, girando.
    final arremesso = _trecho(0, _fimArremesso, Curves.easeOut);
    final inicio = Offset(tela.width * 1.1, tela.height * 1.05);
    final pontoAlto = Offset(tela.width * 0.6, tela.height * 0.25);
    final pontoAberto = centroBola.translate(0, -tamanhoBola * 0.55);
    final t = arremesso;
    // Curva de Bézier quadrática: início → ponto alto → onde a bola abre.
    var posicao = inicio * ((1 - t) * (1 - t)) +
        pontoAlto * (2 * (1 - t) * t) +
        pontoAberto * (t * t);
    var giro = (1 - arremesso) * math.pi * 4;

    // Queda até o chão, com quique.
    final queda = _trecho(_fimSugada, _fimQueda, Curves.bounceOut);
    if (_tempo.value >= _fimSugada) {
      posicao = Offset.lerp(pontoAberto, centroBola, queda)!;
      giro = 0;
    }

    // Abertura da tampa: abre ao chegar e fecha depois de sugar a carta.
    final abre = _trecho(_fimArremesso - 0.02, _fimArremesso + 0.03);
    final fecha = _trecho(_fimSugada - 0.03, _fimSugada);
    final abertura = (abre - fecha).clamp(0.0, 1.0);

    // Balanços: inclina para os lados, apoiada na base.
    var inclinacao = 0.0;
    var botaoAceso = false;
    for (final (inicioBalanco, fimBalanco) in _balancos) {
      if (_tempo.value >= inicioBalanco && _tempo.value <= fimBalanco) {
        final p = _trecho(inicioBalanco, fimBalanco);
        inclinacao = math.sin(p * math.pi * 2) * 0.38 * (1 - p * 0.3);
        botaoAceso = true;
      }
    }
    final capturada = _tempo.value >= _clique;

    return Positioned(
      left: posicao.dx - tamanhoBola / 2,
      top: posicao.dy - tamanhoBola / 2,
      width: tamanhoBola,
      height: tamanhoBola,
      child: Transform.rotate(
        angle: inclinacao,
        alignment: Alignment.bottomCenter,
        child: Transform.rotate(
          angle: giro,
          child: CustomPaint(
            painter: _PokebolaPainter(
              abertura: abertura,
              botaoAceso: botaoAceso,
              capturada: capturada,
            ),
          ),
        ),
      ),
    );
  }

  /// Estrelinhas que saem da bola no "clique" da captura.
  Widget _construirEstrelas(Offset centroBola, double tamanhoBola) {
    final p = _trecho(_clique, _clique + 0.08, Curves.easeOut);
    if (p <= 0 || _tempo.value > _clique + 0.1) return const SizedBox.shrink();
    return Positioned.fill(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _EstrelasPainter(
            centro: centroBola.translate(0, -tamanhoBola * 0.3),
            progresso: p,
            distancia: tamanhoBola * 0.9,
          ),
        ),
      ),
    );
  }

  /// "Gotcha!" em amarelo com contorno azul, entrando com um "pulo".
  Widget _construirGotcha(Size tela, Offset centroBola, double tamanhoBola) {
    final entrada = _trecho(_clique, _clique + 0.06, Curves.elasticOut);
    if (_tempo.value < _clique) return const SizedBox.shrink();
    final tamanhoFonte = math.min(tela.width * 0.2, 96.0);

    TextStyle estilo(Paint? contorno) => TextStyle(
          fontSize: tamanhoFonte,
          fontWeight: FontWeight.w900,
          fontStyle: FontStyle.italic,
          letterSpacing: 2,
          height: 1,
          foreground: contorno,
          color: contorno == null ? const Color(0xFFFFCB05) : null,
        );

    return Positioned(
      left: 0,
      right: 0,
      top: centroBola.dy - tamanhoBola * 0.5 - tamanhoFonte * 1.6,
      child: IgnorePointer(
        child: Center(
          child: Transform.rotate(
            angle: -0.08,
            child: Transform.scale(
              scale: 0.3 + 0.7 * entrada,
              child: Stack(
                children: [
                  // Contorno azul grosso por baixo...
                  Text(
                    'Gotcha!',
                    style: estilo(
                      Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = tamanhoFonte * 0.16
                        ..strokeJoin = StrokeJoin.round
                        ..color = const Color(0xFF2A75BB),
                    ),
                  ),
                  // ...e o amarelo por cima.
                  Text(
                    'Gotcha!',
                    style: estilo(null).copyWith(
                      shadows: const [
                        Shadow(color: Colors.black38, offset: Offset(0, 4)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Desenha a Pokébola: metade de cima vermelha, de baixo branca, faixa
/// preta e o botão no meio. A tampa pode abrir (gira para cima).
class _PokebolaPainter extends CustomPainter {
  final double abertura; // 0 = fechada, 1 = aberta
  final bool botaoAceso; // pisca vermelho durante os balanços
  final bool capturada; // depois do "clique"

  const _PokebolaPainter({
    required this.abertura,
    required this.botaoAceso,
    required this.capturada,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final raio = size.width / 2;
    final centro = Offset(raio, raio);
    final circulo = Rect.fromCircle(center: centro, radius: raio);
    final contorno = Paint()
      ..color = const Color(0xFF1A1A1A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = raio * 0.09;

    // Sombra no chão.
    canvas.drawOval(
      Rect.fromCenter(
          center: centro.translate(0, raio * 1.02),
          width: raio * 1.5,
          height: raio * 0.22),
      Paint()..color = Colors.black.withValues(alpha: 0.35),
    );

    // Metade de baixo (branca).
    canvas.drawArc(circulo, 0, math.pi, true, Paint()..color = Colors.white);
    canvas.drawArc(circulo, 0, math.pi, true, contorno);

    // Metade de cima (vermelha) – gira em torno da "dobradiça" à esquerda.
    canvas.save();
    final dobradica = Offset(0, raio);
    canvas.translate(dobradica.dx, dobradica.dy);
    canvas.rotate(-abertura * 0.9);
    canvas.translate(-dobradica.dx, -dobradica.dy);
    final vermelho = Paint()
      ..shader = const RadialGradient(
        center: Alignment(-0.35, -0.6),
        radius: 1.0,
        colors: [Color(0xFFFF5A4F), Color(0xFFD32F2F), Color(0xFF9E1B1B)],
      ).createShader(circulo);
    canvas.drawArc(circulo, math.pi, math.pi, true, vermelho);
    canvas.drawArc(circulo, math.pi, math.pi, true, contorno);
    // Brilho na tampa.
    canvas.drawOval(
      Rect.fromCenter(
          center: centro.translate(-raio * 0.38, -raio * 0.55),
          width: raio * 0.45,
          height: raio * 0.25),
      Paint()..color = Colors.white.withValues(alpha: 0.45),
    );
    canvas.restore();

    // Faixa preta do meio (só com a bola fechada).
    if (abertura < 0.05) {
      canvas.drawLine(
        Offset(0, raio),
        Offset(size.width, raio),
        Paint()
          ..color = const Color(0xFF1A1A1A)
          ..strokeWidth = raio * 0.16,
      );
    }

    // Botão do meio.
    canvas.drawCircle(
        centro, raio * 0.3, Paint()..color = const Color(0xFF1A1A1A));
    final corDoBotao = botaoAceso
        ? const Color(0xFFFF6B6B)
        : (capturada ? const Color(0xFFFFFFFF) : const Color(0xFFF5F5F5));
    canvas.drawCircle(centro, raio * 0.2, Paint()..color = corDoBotao);
    if (botaoAceso) {
      // Brilho do botão piscando.
      canvas.drawCircle(
        centro,
        raio * 0.32,
        Paint()
          ..color = const Color(0xFFFF3B30).withValues(alpha: 0.5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
    }
    canvas.drawCircle(
      centro,
      raio * 0.2,
      Paint()
        ..color = const Color(0xFF1A1A1A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = raio * 0.04,
    );
  }

  @override
  bool shouldRepaint(_PokebolaPainter antigo) =>
      antigo.abertura != abertura ||
      antigo.botaoAceso != botaoAceso ||
      antigo.capturada != capturada;
}

/// Estrelinhas amarelas que se espalham em círculo e somem.
class _EstrelasPainter extends CustomPainter {
  final Offset centro;
  final double progresso;
  final double distancia;

  const _EstrelasPainter({
    required this.centro,
    required this.progresso,
    required this.distancia,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final pincel = Paint()
      ..color = const Color(0xFFFFE066).withValues(alpha: 1 - progresso * 0.7);
    const quantidade = 8;
    for (var i = 0; i < quantidade; i++) {
      final angulo = i / quantidade * math.pi * 2 - math.pi / 2;
      final ponto = centro +
          Offset(math.cos(angulo), math.sin(angulo)) * (distancia * progresso);
      _desenharEstrela(canvas, ponto, 10 + 6 * (1 - progresso), pincel);
    }
  }

  void _desenharEstrela(Canvas canvas, Offset c, double r, Paint pincel) {
    final caminho = Path();
    for (var i = 0; i < 10; i++) {
      final raio = i.isEven ? r : r * 0.45;
      final angulo = i / 10 * math.pi * 2 - math.pi / 2;
      final ponto = c + Offset(math.cos(angulo), math.sin(angulo)) * raio;
      i == 0
          ? caminho.moveTo(ponto.dx, ponto.dy)
          : caminho.lineTo(ponto.dx, ponto.dy);
    }
    canvas.drawPath(caminho..close(), pincel);
  }

  @override
  bool shouldRepaint(_EstrelasPainter antigo) => antigo.progresso != progresso;
}
