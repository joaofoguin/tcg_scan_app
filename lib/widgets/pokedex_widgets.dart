import 'package:flutter/material.dart';

import '../theme/pokedex_tema.dart';
import '../utils/tipos_carta.dart';

/// A grande lente azul do topo da Pokédex.
class LenteAzul extends StatelessWidget {
  final double tamanho;

  const LenteAzul({super.key, this.tamanho = 64});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: tamanho,
      height: tamanho,
      padding: EdgeInsets.all(tamanho * 0.09),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(color: CoresPokedex.carcaca, width: 2),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2)),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: CoresPokedex.carcaca, width: 1.5),
          gradient: const RadialGradient(
            center: Alignment(-0.35, -0.35),
            radius: 0.95,
            colors: [
              Color(0xFFB8EEFF),
              CoresPokedex.azulLente,
              Color(0xFF0B4F75)
            ],
            stops: [0.0, 0.45, 1.0],
          ),
        ),
        // Reflexo de luz na lente.
        child: Align(
          alignment: const Alignment(-0.45, -0.45),
          child: Container(
            width: tamanho * 0.18,
            height: tamanho * 0.18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
        ),
      ),
    );
  }
}

/// Um LED redondo. Quando [piscando] é true, pisca em loop
/// (usado como indicador de carregamento).
class LedPokedex extends StatefulWidget {
  final Color cor;
  final double tamanho;
  final bool piscando;

  const LedPokedex({
    super.key,
    required this.cor,
    this.tamanho = 12,
    this.piscando = false,
  });

  @override
  State<LedPokedex> createState() => _LedPokedexState();
}

class _LedPokedexState extends State<LedPokedex>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animacao = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  @override
  void initState() {
    super.initState();
    _atualizarAnimacao();
  }

  @override
  void didUpdateWidget(LedPokedex antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.piscando != widget.piscando) _atualizarAnimacao();
  }

  void _atualizarAnimacao() {
    if (widget.piscando) {
      _animacao.repeat(reverse: true);
    } else {
      _animacao
        ..stop()
        ..value = 1;
    }
  }

  @override
  void dispose() {
    _animacao.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 0.25, end: 1.0).animate(_animacao),
      child: Container(
        width: widget.tamanho,
        height: widget.tamanho,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: CoresPokedex.carcaca, width: 1.5),
          gradient: RadialGradient(
            center: const Alignment(-0.4, -0.4),
            colors: [Colors.white, widget.cor],
            stops: const [0.0, 0.55],
          ),
        ),
      ),
    );
  }
}

/// Barra superior no formato da tampa de uma Pokédex:
/// lente azul, três LEDs, título e a "dobradiça" em degrau.
class PokedexAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String titulo;
  final List<Widget>? acoes;
  final PreferredSizeWidget? inferior;
  final bool compacta;
  final bool carregando; // faz os LEDs piscarem

  const PokedexAppBar({
    super.key,
    required this.titulo,
    this.acoes,
    this.inferior,
    this.compacta = false,
    this.carregando = false,
  });

  double get _alturaTopo => compacta ? 68 : 96;
  static const double _alturaDobradica = 16;

  @override
  Size get preferredSize => Size.fromHeight(
      _alturaTopo + _alturaDobradica + (inferior?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final podeVoltar = Navigator.of(context).canPop();

    return Material(
      color: CoresPokedex.vermelho,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: _alturaTopo,
              child: Row(
                children: [
                  if (podeVoltar)
                    const BackButton(color: Colors.white)
                  else
                    const SizedBox(width: 16),
                  LenteAzul(tamanho: compacta ? 44 : 68),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            LedPokedex(
                                cor: CoresPokedex.vermelho,
                                piscando: carregando),
                            const SizedBox(width: 6),
                            LedPokedex(
                                cor: CoresPokedex.ledAmarelo,
                                piscando: carregando),
                            const SizedBox(width: 6),
                            LedPokedex(
                                cor: CoresPokedex.ledVerde,
                                piscando: carregando),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          titulo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: compacta ? 18 : 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ...?acoes,
                  const SizedBox(width: 4),
                ],
              ),
            ),
            const SizedBox(
              height: _alturaDobradica,
              width: double.infinity,
              child: CustomPaint(painter: _DobradicaPainter()),
            ),
            if (inferior != null) inferior!,
          ],
        ),
      ),
    );
  }
}

/// Desenha a linha preta em degrau que separa a tampa do corpo.
class _DobradicaPainter extends CustomPainter {
  const _DobradicaPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final yAlto = 3.0;
    final yBaixo = size.height - 3;
    final xInicioDegrau = size.width * 0.42;
    final xFimDegrau = size.width * 0.50;

    final linha = Path()
      ..moveTo(0, yBaixo)
      ..lineTo(xInicioDegrau, yBaixo)
      ..lineTo(xFimDegrau, yAlto)
      ..lineTo(size.width, yAlto);

    // Sombra mais escura abaixo da linha, dando profundidade.
    final sombra = Path.from(linha)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(sombra, Paint()..color = CoresPokedex.vermelhoEscuro);

    canvas.drawPath(
      linha,
      Paint()
        ..color = CoresPokedex.carcaca
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Área clara de conteúdo, com cantos arredondados, "encaixada"
/// no corpo vermelho da Pokédex.
class PainelPokedex extends StatelessWidget {
  final Widget child;

  const PainelPokedex({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(6, 0, 6, 0),
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: CoresPokedex.painel,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: child,
    );
  }
}

/// Moldura cinza de tela, com o canto inferior esquerdo cortado,
/// dois LEDs em cima e um botão + "alto-falante" embaixo.
class TelaPokedex extends StatelessWidget {
  final Widget child;

  const TelaPokedex({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: CoresPokedex.moldura,
        border: Border.all(color: CoresPokedex.carcaca, width: 2),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(10),
          topRight: Radius.circular(10),
          bottomRight: Radius.circular(10),
          bottomLeft: Radius.circular(40),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              LedPokedex(cor: CoresPokedex.vermelho, tamanho: 8),
              SizedBox(width: 10),
              LedPokedex(cor: CoresPokedex.vermelho, tamanho: 8),
            ],
          ),
          const SizedBox(height: 8),
          Flexible(
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: CoresPokedex.carcaca, width: 2),
                borderRadius: BorderRadius.circular(6),
              ),
              clipBehavior: Clip.antiAlias,
              child: child,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const LedPokedex(cor: CoresPokedex.vermelho, tamanho: 16),
              const Spacer(),
              // "Alto-falante": quatro tracinhos.
              Column(
                children: List.generate(
                  4,
                  (_) => Container(
                    width: 26,
                    height: 2.5,
                    margin: const EdgeInsets.symmetric(vertical: 1.5),
                    color: CoresPokedex.carcaca,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tela escura de dados, estilo visor (LCD verde).
class VisorLcd extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;

  const VisorLcd({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: CoresPokedex.telaLcd,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CoresPokedex.carcaca, width: 3),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 3, offset: Offset(0, 2)),
        ],
      ),
      child: DefaultTextStyle(
        style: const TextStyle(
          color: CoresPokedex.textoLcd,
          fontFamily: fonteMono,
          fontSize: 13,
        ),
        child: child,
      ),
    );
  }
}

/// "Pílula" colorida com o tipo da carta, como nas fichas da Pokédex.
class TipoBadge extends StatelessWidget {
  final String tipo;
  final bool pequeno;

  const TipoBadge({super.key, required this.tipo, this.pequeno = false});

  @override
  Widget build(BuildContext context) {
    final cor = corDoTipo(tipo);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: pequeno ? 7 : 12,
        vertical: pequeno ? 2 : 5,
      ),
      decoration: BoxDecoration(
        color: cor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(iconeDoTipo(tipo), size: pequeno ? 11 : 15, color: Colors.white),
          SizedBox(width: pequeno ? 3 : 5),
          Text(
            tipo.toUpperCase(),
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: pequeno ? 9 : 12,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

/// Linha vermelha que sobe e desce sobre a foto enquanto a carta é
/// "escaneada" (efeito visual do reconhecimento).
class LinhaDeScan extends StatefulWidget {
  const LinhaDeScan({super.key});

  @override
  State<LinhaDeScan> createState() => _LinhaDeScanState();
}

class _LinhaDeScanState extends State<LinhaDeScan>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animacao = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _animacao.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animacao,
      builder: (context, _) => Align(
        alignment: Alignment(0, -1 + 2 * _animacao.value),
        child: Container(
          height: 3,
          decoration: const BoxDecoration(
            color: CoresPokedex.vermelho,
            boxShadow: [
              BoxShadow(
                color: CoresPokedex.vermelho,
                blurRadius: 12,
                spreadRadius: 2,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Número no estilo "#006" a partir de "006/165".
String numeroPokedex(String numero) {
  final local = numero.split('/').first.trim();
  if (local.isEmpty) return '#---';
  return '#${local.padLeft(3, '0')}';
}
