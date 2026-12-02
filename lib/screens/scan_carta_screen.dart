import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/carta.dart';
import '../services/armazenamento_service.dart';
import '../services/camera_service.dart';
import '../services/catalogo_service.dart';
import '../services/reconhecimento_service.dart';
import '../theme/pokedex_tema.dart';
import '../widgets/foto_carta.dart';
import '../widgets/pokedex_widgets.dart';
import 'busca_catalogo_screen.dart';

/// Estados possíveis da tela de scan.
enum _EstadoScan {
  iniciando, // pedindo permissão / ligando a câmera
  semPermissao, // usuário negou a câmera
  semPermissaoPermanente, // negou e marcou "não perguntar de novo"
  semCamera, // aparelho sem câmera ou erro ao ligar
  escaneando, // procurando uma carta na imagem da câmera
  pausado,
  encontrada, // carta reconhecida: mostra a imagem oficial
  indisponivel, // navegador: sem leitor de texto (ML Kit)
}

/// Tela de scan: mostra a câmera ao vivo dentro da "tela" da Pokédex e,
/// a cada instante, lê o texto da carta (nome e número "006/165").
/// Quando reconhece, troca a câmera pela imagem oficial da carta (API).
/// As fotos usadas na leitura são temporárias e apagadas na hora:
/// o app guarda só os dados e a imagem oficial do catálogo.
class ScanCartaScreen extends StatefulWidget {
  /// Botão destacado ao reconhecer (depende da aba de onde veio).
  final StatusCarta statusPadrao;

  const ScanCartaScreen({super.key, this.statusPadrao = StatusCarta.tenho});

  @override
  State<ScanCartaScreen> createState() => _ScanCartaScreenState();
}

class _ScanCartaScreenState extends State<ScanCartaScreen>
    with WidgetsBindingObserver {
  final CameraService _camera = CameraService();
  final ReconhecimentoService _reconhecimento = ReconhecimentoService();
  final CatalogoService _catalogo = CatalogoService();
  final ArmazenamentoService _armazenamento = ArmazenamentoService();

  CameraController? _controle;
  _EstadoScan _estado = _EstadoScan.iniciando;
  String _mensagem = 'Ligando a câmera...';
  Carta? _cartaEncontrada;
  bool _salvando = false;
  bool _lendoImagem = false; // evita duas leituras ao mesmo tempo
  String? _ultimaBuscaSemResultado; // não repete a mesma busca sem sucesso
  int _geracaoDoScan = 0; // garante que só um "loop" de scan rode por vez
  int _cartasAdicionadas = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (ReconhecimentoService.disponivel) {
      _iniciarCamera();
    } else {
      _estado = _EstadoScan.indisponivel;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _geracaoDoScan++; // encerra o loop de scan
    _controle?.dispose();
    super.dispose();
  }

  /// Libera a câmera quando o app vai para segundo plano e liga de novo
  /// ao voltar (por exemplo, depois de liberar a permissão nas configurações).
  @override
  void didChangeAppLifecycleState(AppLifecycleState estadoDoApp) {
    if (estadoDoApp == AppLifecycleState.inactive ||
        estadoDoApp == AppLifecycleState.paused) {
      final controle = _controle;
      if (controle != null) {
        _geracaoDoScan++;
        _controle = null;
        controle.dispose();
      }
    } else if (estadoDoApp == AppLifecycleState.resumed &&
        _controle == null &&
        _estado != _EstadoScan.indisponivel) {
      _iniciarCamera();
    }
  }

  // ---------------------------------------------------------------------
  // Câmera
  // ---------------------------------------------------------------------

  Future<void> _iniciarCamera() async {
    if (_estado != _EstadoScan.encontrada) {
      setState(() {
        _estado = _EstadoScan.iniciando;
        _mensagem = 'Ligando a câmera...';
      });
    }

    // 1. Permissão, pedida no momento em que a câmera vai ser usada.
    final permissao = await _camera.pedirPermissao();
    if (!mounted) return;
    if (permissao != StatusPermissao.concedida) {
      if (_estado != _EstadoScan.encontrada) {
        setState(() => _estado = permissao == StatusPermissao.negadaPermanente
            ? _EstadoScan.semPermissaoPermanente
            : _EstadoScan.semPermissao);
      }
      return;
    }

    // 2. Liga a câmera traseira.
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() {
          _estado = _EstadoScan.semCamera;
          _mensagem = 'Nenhuma câmera encontrada neste aparelho.';
        });
        return;
      }
      final traseira = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controle = CameraController(
        traseira,
        // 1080p: o número da carta ("050/132") é bem pequeno, e com menos
        // resolução o leitor de texto não consegue lê-lo.
        ResolutionPreset.veryHigh,
        enableAudio: false,
      );
      await controle.initialize();
      try {
        await controle.setFlashMode(FlashMode.off);
      } catch (_) {
        // Alguns aparelhos/emuladores não têm flash: tudo bem.
      }
      if (!mounted) {
        await controle.dispose();
        return;
      }
      setState(() => _controle = controle);
      if (_estado != _EstadoScan.encontrada) _comecarScan();
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() {
        _estado = _EstadoScan.semCamera;
        _mensagem = 'Não foi possível ligar a câmera (${e.code}).';
      });
    }
  }

  // ---------------------------------------------------------------------
  // Scan
  // ---------------------------------------------------------------------

  void _comecarScan() {
    setState(() {
      _estado = _EstadoScan.escaneando;
      _cartaEncontrada = null;
      _ultimaBuscaSemResultado = null;
      _mensagem = 'Aponte a câmera para a carta';
    });
    _loopDeScan(++_geracaoDoScan);
  }

  void _pausar() {
    _geracaoDoScan++;
    setState(() {
      _estado = _EstadoScan.pausado;
      _mensagem = 'Scan pausado';
    });
  }

  /// Tira uma "foto" da câmera de tempos em tempos e tenta reconhecer.
  Future<void> _loopDeScan(int geracao) async {
    while (mounted &&
        geracao == _geracaoDoScan &&
        _estado == _EstadoScan.escaneando) {
      await _lerQuadroDaCamera();
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
  }

  Future<void> _lerQuadroDaCamera() async {
    final controle = _controle;
    if (controle == null ||
        !controle.value.isInitialized ||
        controle.value.isTakingPicture ||
        _lendoImagem) {
      return;
    }

    _lendoImagem = true;
    String? caminhoTemporario;
    try {
      final quadro = await controle.takePicture();
      caminhoTemporario = quadro.path;
      await _reconhecerImagem(caminhoTemporario, daGaleria: false);
    } on CameraException {
      // A câmera foi fechada no meio (app em segundo plano): ignora.
    } finally {
      _lendoImagem = false;
      // A foto só serviu para a leitura: é apagada na hora.
      if (caminhoTemporario != null) _apagarTemporario(caminhoTemporario);
    }
  }

  /// Lê o texto da imagem e procura a carta no catálogo.
  Future<void> _reconhecerImagem(String caminho,
      {required bool daGaleria}) async {
    final dados = await _reconhecimento.lerCarta(caminho);
    if (!mounted) return;
    if (!daGaleria && _estado != _EstadoScan.escaneando) return;

    // Sem o número "006/165" não dá para saber a edição da carta.
    if (dados.numeroLocal == null) {
      final dica = dados.nome != null
          ? 'Li "${dados.nome}". Enquadre também o número no rodapé.'
          : 'Aponte a câmera para a carta inteira';
      _atualizarMensagem(dica);
      if (daGaleria) {
        _mostrarMensagem('Não consegui ler o número da carta nessa imagem.');
      }
      return;
    }

    final chave = '${dados.nome}|${dados.numeroCompleto}';
    if (!daGaleria && chave == _ultimaBuscaSemResultado) return;

    _atualizarMensagem('Li ${dados.numeroCompleto}. Buscando no catálogo...');
    try {
      final carta = await _catalogo.identificarCarta(
        nome: dados.nome,
        numeroLocal: dados.numeroLocal,
        totalColecao: dados.totalColecao,
        status: widget.statusPadrao,
      );
      if (!mounted) return;

      if (carta == null) {
        _ultimaBuscaSemResultado = chave;
        _atualizarMensagem(
          'Não achei ${dados.numeroCompleto} no catálogo. Ajuste a carta.',
        );
        if (daGaleria) _mostrarMensagem('Carta não encontrada no catálogo.');
        return;
      }

      // Reconheceu! Para o scan e mostra a imagem oficial.
      HapticFeedback.mediumImpact();
      _geracaoDoScan++;
      setState(() {
        _estado = _EstadoScan.encontrada;
        _cartaEncontrada = carta;
      });
    } on CatalogoException catch (e) {
      _atualizarMensagem(e.mensagem);
      if (daGaleria) _mostrarMensagem(e.mensagem);
      // Sem internet: espera um pouco antes de tentar de novo.
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }

  /// Alternativa à câmera: reconhecer a carta a partir de uma imagem.
  Future<void> _usarGaleria() async {
    final estavaEscaneando = _estado == _EstadoScan.escaneando;
    if (estavaEscaneando) _pausar();

    final caminho = await _camera.escolherDaGaleria();
    if (!mounted) return;
    if (caminho == null) {
      if (estavaEscaneando) _comecarScan();
      return;
    }

    setState(() {
      _lendoImagem = true;
      _mensagem = 'Lendo a imagem...';
    });
    try {
      await _reconhecerImagem(caminho, daGaleria: true);
    } catch (e) {
      _mostrarMensagem('Não foi possível ler essa imagem.');
    } finally {
      _apagarTemporario(caminho);
      if (mounted) setState(() => _lendoImagem = false);
    }
    if (mounted && _estado != _EstadoScan.encontrada && estavaEscaneando) {
      _comecarScan();
    }
  }

  void _apagarTemporario(String caminho) {
    File(caminho).delete().catchError((_) => File(caminho));
  }

  /// Depois de adicionar (ou se não era a carta certa), volta a escanear.
  void _voltarAoScan() {
    final controle = _controle;
    if (controle != null && controle.value.isInitialized) {
      _comecarScan();
    } else {
      setState(() => _cartaEncontrada = null);
      _iniciarCamera();
    }
  }

  // ---------------------------------------------------------------------
  // Salvar
  // ---------------------------------------------------------------------

  Future<void> _adicionar(StatusCarta status) async {
    final carta = _cartaEncontrada;
    if (carta == null) return;
    setState(() => _salvando = true);

    try {
      final cartas = await _armazenamento.carregarCartas();
      final existente =
          cartas.where((c) => c.catalogoId == carta.catalogoId).firstOrNull;

      final String mensagem;
      if (existente == null) {
        await _armazenamento.salvarCarta(carta.copyWith(status: status));
        mensagem = status == StatusCarta.tenho
            ? '${carta.nome} adicionada à coleção ✅'
            : '${carta.nome} adicionada à lista "Quero" ❤️';
      } else if (status == StatusCarta.tenho &&
          existente.status == StatusCarta.tenho) {
        // Já tinha: conta mais uma cópia.
        final nova = existente.copyWith(quantidade: existente.quantidade + 1);
        await _armazenamento.salvarCarta(nova);
        mensagem = 'Você já tinha essa carta: agora são ${nova.quantidade}.';
      } else if (status == StatusCarta.tenho) {
        // Estava na lista de desejos: "consegui!"
        await _armazenamento
            .salvarCarta(existente.copyWith(status: StatusCarta.tenho));
        mensagem = 'Consegui! ${carta.nome} saiu da lista "Quero" 🎉';
      } else {
        mensagem = existente.status == StatusCarta.quero
            ? 'Essa carta já está na lista "Quero".'
            : 'Você já tem essa carta na coleção.';
      }

      _cartasAdicionadas++;
      _mostrarMensagem(mensagem);
      if (!mounted) return;
      setState(() => _salvando = false);
      _voltarAoScan(); // pronto para a próxima carta
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      _mostrarMensagem('Não foi possível salvar a carta. Tente novamente.');
    }
  }

  void _atualizarMensagem(String texto) {
    if (mounted) setState(() => _mensagem = texto);
  }

  void _mostrarMensagem(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto)));
  }

  // ---------------------------------------------------------------------
  // Interface
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PokedexAppBar(
        titulo: 'Escanear carta',
        compacta: true,
        carregando: _estado == _EstadoScan.escaneando || _salvando,
      ),
      body: PainelPokedex(
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Center(
                    child: TelaPokedex(
                      child: AspectRatio(
                        aspectRatio: 63 / 88, // formato de uma carta
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 350),
                          child: KeyedSubtree(
                            key: ValueKey(_estado),
                            child: _construirVisor(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Visor com o que o scan está fazendo agora.
              if (_estado == _EstadoScan.escaneando ||
                  _estado == _EstadoScan.pausado ||
                  _estado == _EstadoScan.iniciando)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: VisorLcd(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Text(
                      _lendoImagem ? '▶ $_mensagem' : _mensagem,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                    ),
                  ),
                ),
              _construirPainelInferior(),
            ],
          ),
        ),
      ),
    );
  }

  /// O que aparece dentro da "tela" da Pokédex.
  Widget _construirVisor() {
    switch (_estado) {
      case _EstadoScan.encontrada:
        final carta = _cartaEncontrada!;
        return Stack(
          fit: StackFit.expand,
          children: [
            FotoCarta(
              imagemUrl: carta.imagemUrl,
              tipo: carta.tipo,
              altaQualidade: true,
              tamanhoIcone: 96,
            ),
            const Positioned(
              top: 8,
              right: 8,
              child: _SeloReconhecida(),
            ),
          ],
        );

      case _EstadoScan.indisponivel:
        return const _AvisoNoVisor(
          icone: Icons.phonelink_erase,
          texto: 'O scan usa a câmera e o leitor de texto do celular.\n'
              'Use o app no Android ou busque a carta no catálogo.',
        );

      case _EstadoScan.semPermissao:
      case _EstadoScan.semPermissaoPermanente:
        return const _AvisoNoVisor(
          icone: Icons.no_photography,
          texto: 'Sem permissão da câmera.\nNão dá para escanear ao vivo, '
              'mas você pode usar uma imagem da galeria.',
        );

      case _EstadoScan.semCamera:
        return _AvisoNoVisor(icone: Icons.videocam_off, texto: _mensagem);

      case _EstadoScan.iniciando:
      case _EstadoScan.escaneando:
      case _EstadoScan.pausado:
        final controle = _controle;
        if (controle == null || !controle.value.isInitialized) {
          return const _AvisoNoVisor(
            icone: Icons.photo_camera,
            texto: 'Ligando a câmera...',
            carregando: true,
          );
        }
        return _construirCameraAoVivo(controle);
    }
  }

  Widget _construirCameraAoVivo(CameraController controle) {
    final tamanho = controle.value.previewSize ?? const Size(1280, 720);
    return Stack(
      fit: StackFit.expand,
      children: [
        // A imagem da câmera preenche a tela (corta as sobras).
        ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              // O preview vem "deitado": troca largura e altura.
              width: tamanho.height,
              height: tamanho.width,
              child: CameraPreview(controle),
            ),
          ),
        ),
        // Moldura-guia para encaixar a carta.
        Container(
          margin: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.white70, width: 2),
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        if (_estado == _EstadoScan.escaneando) const LinhaDeScan(),
        // A mensagem do scan fica fora da imagem (no visor abaixo), para
        // não esconder o número da carta, que fica no rodapé.
      ],
    );
  }

  Widget _construirPainelInferior() {
    final Widget conteudo;
    switch (_estado) {
      case _EstadoScan.encontrada:
        conteudo = _painelCartaEncontrada(_cartaEncontrada!);
      case _EstadoScan.indisponivel:
        conteudo = FilledButton.icon(
          onPressed: () => Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) =>
                  BuscaCatalogoScreen(statusPadrao: widget.statusPadrao),
            ),
          ),
          icon: const Icon(Icons.travel_explore),
          label: const Text('Buscar no catálogo'),
        );
      case _EstadoScan.semPermissao:
      case _EstadoScan.semPermissaoPermanente:
        final permanente = _estado == _EstadoScan.semPermissaoPermanente;
        conteudo = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              permanente
                  ? 'A câmera foi bloqueada ("não perguntar de novo"). '
                      'Libere nas configurações do app para escanear.'
                  : 'Você negou a câmera. Toque em "Permitir câmera" para '
                      'tentar de novo.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed:
                  permanente ? _camera.abrirConfiguracoes : _iniciarCamera,
              icon: Icon(permanente ? Icons.settings : Icons.photo_camera),
              label:
                  Text(permanente ? 'Abrir configurações' : 'Permitir câmera'),
            ),
            const SizedBox(height: 8),
            _botaoGaleria(),
          ],
        );
      case _EstadoScan.semCamera:
        conteudo = _botaoGaleria();
      case _EstadoScan.iniciando:
      case _EstadoScan.escaneando:
      case _EstadoScan.pausado:
        final escaneando = _estado == _EstadoScan.escaneando;
        conteudo = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: _botaoGaleria()),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _estado == _EstadoScan.iniciando
                        ? null
                        : (escaneando ? _pausar : _comecarScan),
                    icon: Icon(escaneando ? Icons.pause : Icons.play_arrow),
                    label: Text(escaneando ? 'Pausar' : 'Escanear'),
                  ),
                ),
              ],
            ),
            if (_cartasAdicionadas > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '$_cartasAdicionadas carta(s) adicionada(s) neste scan',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontFamily: fonteMono),
                ),
              ),
          ],
        );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: conteudo,
    );
  }

  Widget _botaoGaleria() {
    return OutlinedButton.icon(
      onPressed: _lendoImagem || _salvando ? null : _usarGaleria,
      icon: const Icon(Icons.photo_library),
      label: const Text('Galeria'),
    );
  }

  /// Dados da carta reconhecida e os botões para adicionar.
  Widget _painelCartaEncontrada(Carta carta) {
    final queroPrimeiro = widget.statusPadrao == StatusCarta.quero;

    final botaoTenho =
        (queroPrimeiro ? FilledButton.tonalIcon : FilledButton.icon)(
      onPressed: _salvando ? null : () => _adicionar(StatusCarta.tenho),
      icon: const Icon(Icons.catching_pokemon),
      label: const Text('Tenho'),
    );
    final botaoQuero =
        (queroPrimeiro ? FilledButton.icon : FilledButton.tonalIcon)(
      onPressed: _salvando ? null : () => _adicionar(StatusCarta.quero),
      icon: const Icon(Icons.favorite),
      label: const Text('Quero'),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(
                carta.nome,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            Text(
              numeroPokedex(carta.numero),
              style: const TextStyle(
                fontFamily: fonteMono,
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black38,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            TipoBadge(tipo: carta.tipo, pequeno: true),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${carta.descricaoCurta} · ${carta.raridade}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: botaoTenho),
            const SizedBox(width: 10),
            Expanded(child: botaoQuero),
          ],
        ),
        TextButton.icon(
          onPressed: _salvando ? null : _voltarAoScan,
          icon: const Icon(Icons.refresh),
          label: const Text('Não é essa? Escanear de novo'),
        ),
      ],
    );
  }
}

/// Selo "RECONHECIDA" sobre a imagem oficial.
class _SeloReconhecida extends StatelessWidget {
  const _SeloReconhecida();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: CoresPokedex.telaLcd,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: CoresPokedex.textoLcd),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle, size: 14, color: CoresPokedex.textoLcd),
          SizedBox(width: 4),
          Text(
            'RECONHECIDA',
            style: TextStyle(
              color: CoresPokedex.textoLcd,
              fontFamily: fonteMono,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

/// Mensagem centralizada dentro do visor (sem câmera, sem permissão...).
class _AvisoNoVisor extends StatelessWidget {
  final IconData icone;
  final String texto;
  final bool carregando;

  const _AvisoNoVisor({
    required this.icone,
    required this.texto,
    this.carregando = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: CoresPokedex.telaLcd,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (carregando)
            const CircularProgressIndicator(color: CoresPokedex.textoLcd)
          else
            Icon(icone, size: 48, color: CoresPokedex.textoLcd),
          const SizedBox(height: 12),
          Text(
            texto,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: CoresPokedex.textoLcd,
              fontFamily: fonteMono,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}
