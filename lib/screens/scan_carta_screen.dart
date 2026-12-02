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
import '../widgets/captura_pokebola.dart';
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
  DateTime _ultimaBuscaPorNome = DateTime(2000);
  Offset? _pontoDeFoco; // onde o usuário tocou para focar
  bool _pedindoPermissao = false; // a janela de permissão está aberta
  bool _ligandoCamera = false;
  // Para a animação do visor: cada troca de estado ganha uma chave nova.
  // (Usar o próprio estado como chave quebrava quando ele ia e voltava
  // rápido, ex.: "ligando" → "sem permissão" → "ligando".)
  _EstadoScan? _estadoDoVisor;
  int _versaoDoVisor = 0;
  String? _numeroDoQuadroAnterior; // para o "voto" entre quadros
  final Map<String, Carta> _cartasPorNumero = {}; // evita buscar de novo
  DateTime _inicioDoScan = DateTime.now();
  bool _mostrarDicaDeReflexo = false;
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
    _reconhecimento.fechar(); // libera o leitor de texto da memória
    super.dispose();
  }

  /// Libera a câmera quando o app vai para segundo plano e liga de novo
  /// ao voltar.
  ///
  /// Cuidado: a própria janela de permissão do Android faz o app "sair e
  /// voltar". Por isso, enquanto a permissão está sendo pedida, esses
  /// eventos são ignorados; e, sem permissão, ao voltar o app só CONSULTA
  /// se ela foi liberada (nas configurações), sem pedir de novo. Pedir de
  /// novo sozinho transformaria uma recusa em duas, e o Android passaria a
  /// tratar como "não perguntar novamente".
  @override
  void didChangeAppLifecycleState(AppLifecycleState estadoDoApp) {
    if (_pedindoPermissao) return;

    if (estadoDoApp == AppLifecycleState.inactive ||
        estadoDoApp == AppLifecycleState.paused) {
      final controle = _controle;
      if (controle != null) {
        _geracaoDoScan++;
        _controle = null;
        controle.dispose();
      }
    } else if (estadoDoApp == AppLifecycleState.resumed) {
      if (_estado == _EstadoScan.semPermissao ||
          _estado == _EstadoScan.semPermissaoPermanente) {
        _verificarSeLiberouACamera();
      } else if (_controle == null &&
          _estado != _EstadoScan.indisponivel &&
          _estado != _EstadoScan.semCamera) {
        _iniciarCamera();
      }
    }
  }

  /// Ao voltar das configurações: se a câmera foi liberada, liga.
  Future<void> _verificarSeLiberouACamera() async {
    final permissao = await _camera.consultarPermissao();
    if (mounted && permissao == StatusPermissao.concedida) _iniciarCamera();
  }

  // ---------------------------------------------------------------------
  // Câmera
  // ---------------------------------------------------------------------

  Future<void> _iniciarCamera() async {
    if (_ligandoCamera) return; // evita duas inicializações ao mesmo tempo
    _ligandoCamera = true;
    try {
      await _ligarCamera();
    } finally {
      _ligandoCamera = false;
    }
  }

  Future<void> _ligarCamera() async {
    if (_estado != _EstadoScan.encontrada) {
      setState(() {
        _estado = _EstadoScan.iniciando;
        _mensagem = 'Ligando a câmera...';
      });
    }

    // 1. Permissão, pedida no momento em que a câmera vai ser usada.
    _pedindoPermissao = true;
    final StatusPermissao permissao;
    try {
      permissao = await _camera.pedirPermissao();
    } finally {
      _pedindoPermissao = false;
    }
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
        // A maior resolução que a câmera oferecer: o número da carta
        // ("050/132") é bem pequeno, e com poucos pixels o leitor de texto
        // não consegue lê-lo.
        ResolutionPreset.max,
        enableAudio: false,
      );
      await controle.initialize();
      // Flash desligado (reflete no plástico/holo) e foco automático
      // contínuo. Alguns aparelhos/emuladores não suportam: tudo bem.
      try {
        await controle.setFlashMode(FlashMode.off);
      } catch (_) {}
      try {
        await controle.setFocusMode(FocusMode.auto);
      } catch (_) {}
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
      _numeroDoQuadroAnterior = null;
      _inicioDoScan = DateTime.now();
      _mostrarDicaDeReflexo = false;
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
      // Muito tempo sem reconhecer costuma ser reflexo (holo, plástico):
      // mostra a dica que os apps de scan dão nesses casos.
      if (mounted &&
          !_mostrarDicaDeReflexo &&
          _estado == _EstadoScan.escaneando &&
          DateTime.now().difference(_inicioDoScan).inSeconds >= 6) {
        setState(() => _mostrarDicaDeReflexo = true);
      }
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

    if (!dados.leuAlgo) {
      _atualizarMensagem('Aponte a câmera para a carta inteira');
      if (daGaleria) _mostrarMensagem('Não consegui ler a carta nessa imagem.');
      return;
    }

    // Sem o número, ainda dá para tentar pelo nome (só aceita se o nome
    // apontar para uma única carta). Como é uma busca na internet, faz no
    // máximo uma a cada 3 segundos.
    final semNumero = dados.numeroLocal == null;
    if (semNumero && !daGaleria) {
      final agora = DateTime.now();
      if (agora.difference(_ultimaBuscaPorNome).inSeconds < 3) {
        _atualizarMensagem(
            'Li "${dados.nome}". Enquadre também o número no rodapé.');
        return;
      }
      _ultimaBuscaPorNome = agora;
    }

    final chave = '${dados.nome}|${dados.numeroCompleto}';
    if (!daGaleria && chave == _ultimaBuscaSemResultado) {
      if (semNumero) {
        _atualizarMensagem(
            'Li "${dados.nome}". Enquadre também o número no rodapé.');
      }
      return;
    }

    _atualizarMensagem(semNumero
        ? 'Li "${dados.nome}". Buscando no catálogo...'
        : 'Li ${dados.numeroCompleto}. Buscando no catálogo...');
    try {
      final Carta? carta;
      if (semNumero) {
        // Só o nome: se houver várias edições, escolhe pela imagem (cores
        // da foto x imagem oficial de cada edição).
        carta = await _catalogo.identificarPorNomeEImagem(
          nome: dados.nome!,
          caminhoFoto: caminho,
          status: widget.statusPadrao,
        );
      } else {
        // Pelo número (guardando o resultado, para o 2º quadro não
        // precisar buscar de novo na internet).
        final numero = dados.numeroCompleto!;
        carta = _cartasPorNumero[numero] ??
            await _catalogo.identificarCarta(
              nome: dados.nome,
              numeroLocal: dados.numeroLocal,
              totalColecao: dados.totalColecao,
              codigoColecaoLido: dados.codigoColecaoLido,
              caminhoFoto: caminho,
              status: widget.statusPadrao,
            );
        if (carta != null) _cartasPorNumero[numero] = carta;
      }
      if (!mounted) return;

      if (carta == null) {
        _ultimaBuscaSemResultado = chave;
        _atualizarMensagem(semNumero
            ? 'Li "${dados.nome}". Enquadre também o número no rodapé.'
            : 'Não achei ${dados.numeroCompleto} no catálogo. Ajuste a carta.');
        if (daGaleria) _mostrarMensagem('Carta não encontrada no catálogo.');
        return;
      }

      // Confirmação, como fazem os apps de scan: um número lido errado
      // ("058" no lugar de "050") também existe no catálogo e daria a carta
      // errada. Então só aceita se o nome lido bater com o da carta, ou se
      // o mesmo número aparecer em dois quadros. (Pela galeria só há uma
      // imagem, então aceita direto e o usuário confere.)
      if (!semNumero && !daGaleria) {
        final nomeConfere =
            dados.nome != null && nomesParecidos(dados.nome!, carta.nome);
        final repetiu = _numeroDoQuadroAnterior == dados.numeroCompleto;
        _numeroDoQuadroAnterior = dados.numeroCompleto;
        if (!nomeConfere && !repetiu) {
          _atualizarMensagem('Li ${dados.numeroCompleto}. Confirmando...');
          return;
        }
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
      if (!mounted) return;
      // "Tenho": a carta é dele – animação de captura na Pokébola!
      if (status == StatusCarta.tenho) {
        await mostrarCapturaDaCarta(
          context,
          imagemUrl: carta.imagemUrl,
          tipo: carta.tipo,
        );
      }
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
                            key: ValueKey(_chaveDoVisor()),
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
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _lendoImagem ? '▶ $_mensagem' : _mensagem,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                        ),
                        if (_mostrarDicaDeReflexo &&
                            _estado == _EstadoScan.escaneando)
                          const Padding(
                            padding: EdgeInsets.only(top: 4),
                            child: Text(
                              'Dica: incline a carta uns 15° para tirar o '
                              'reflexo e toque no número para focar.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: CoresPokedex.ledAmarelo,
                                fontSize: 11,
                              ),
                            ),
                          ),
                      ],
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

  /// Chave única para cada troca do visor: o AnimatedSwitcher mantém o
  /// conteúdo antigo na tela durante a transição, e duas chaves iguais ao
  /// mesmo tempo derrubam a tela ("Duplicate keys found").
  int _chaveDoVisor() {
    if (_estado != _estadoDoVisor) {
      _estadoDoVisor = _estado;
      _versaoDoVisor++;
    }
    return _versaoDoVisor;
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
    // Tocar na imagem foca naquele ponto (ajuda com o número pequeno).
    return LayoutBuilder(
      builder: (context, limites) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (toque) =>
            _focarEm(controle, toque.localPosition, limites.biggest),
        child: _camadasDaCamera(controle, tamanho),
      ),
    );
  }

  /// Foca e ajusta a exposição no ponto tocado, e mostra um anel ali.
  Future<void> _focarEm(
      CameraController controle, Offset posicao, Size area) async {
    final ponto = Offset(
      (posicao.dx / area.width).clamp(0.0, 1.0),
      (posicao.dy / area.height).clamp(0.0, 1.0),
    );
    setState(() => _pontoDeFoco = posicao);
    try {
      await controle.setFocusPoint(ponto);
      await controle.setExposurePoint(ponto);
    } catch (_) {
      // Câmera sem foco ajustável (comum em webcams/emulador): tudo bem.
    }
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted && _pontoDeFoco == posicao) {
      setState(() => _pontoDeFoco = null);
    }
  }

  Widget _camadasDaCamera(CameraController controle, Size tamanho) {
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
        // Anel de foco onde o usuário tocou.
        if (_pontoDeFoco != null)
          Positioned(
            left: _pontoDeFoco!.dx - 28,
            top: _pontoDeFoco!.dy - 28,
            child: IgnorePointer(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: CoresPokedex.ledAmarelo, width: 2),
                ),
              ),
            ),
          ),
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
