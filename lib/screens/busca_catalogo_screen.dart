import 'package:flutter/material.dart';

import '../models/carta.dart';
import '../models/carta_catalogo.dart';
import '../services/armazenamento_service.dart';
import '../services/catalogo_service.dart';
import '../theme/pokedex_tema.dart';
import '../widgets/pokedex_widgets.dart';

/// Tela de busca no catálogo online de cartas (API TCGdex).
/// O usuário digita um nome, escolhe a versão da carta na grade
/// e adiciona à lista de desejos ou à coleção com um toque.
class BuscaCatalogoScreen extends StatefulWidget {
  /// Lista para onde a carta vai por padrão (depende da aba de origem).
  final StatusCarta statusPadrao;

  const BuscaCatalogoScreen({
    super.key,
    this.statusPadrao = StatusCarta.quero,
  });

  @override
  State<BuscaCatalogoScreen> createState() => _BuscaCatalogoScreenState();
}

class _BuscaCatalogoScreenState extends State<BuscaCatalogoScreen> {
  final CatalogoService _catalogo = CatalogoService();
  final ArmazenamentoService _armazenamento = ArmazenamentoService();
  final TextEditingController _buscaController = TextEditingController();

  List<CartaCatalogo> _resultados = [];
  bool _carregando = false;
  bool _jaBuscou = false;
  String? _erro;
  String? _idSendoAdicionado; // mostra carregamento só na carta tocada

  /// Ids do catálogo que o usuário já tem salvos, para marcar na grade.
  Set<String> _idsJaSalvos = {};

  @override
  void initState() {
    super.initState();
    _carregarIdsSalvos();
  }

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  Future<void> _carregarIdsSalvos() async {
    final cartas = await _armazenamento.carregarCartas();
    if (!mounted) return;
    setState(() {
      _idsJaSalvos =
          cartas.map((c) => c.catalogoId).whereType<String>().toSet();
    });
  }

  Future<void> _buscar() async {
    final termo = _buscaController.text.trim();
    if (termo.length < 3) {
      _mostrarMensagem('Digite pelo menos 3 letras do nome da carta.');
      return;
    }
    FocusScope.of(context).unfocus(); // fecha o teclado

    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      final resultados = await _catalogo.buscarPorNome(termo);
      if (!mounted) return;
      setState(() {
        _resultados = resultados;
        _jaBuscou = true;
        _carregando = false;
      });
    } on CatalogoException catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = e.mensagem;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = 'Não foi possível buscar as cartas. Tente novamente.';
        _carregando = false;
      });
    }
  }

  /// Busca os detalhes da carta escolhida e salva no aparelho.
  Future<void> _adicionar(
      CartaCatalogo cartaCatalogo, StatusCarta status) async {
    setState(() => _idSendoAdicionado = cartaCatalogo.id);
    try {
      final carta = await _catalogo.criarCartaDoCatalogo(
        cartaCatalogo.id,
        status: status,
      );
      await _armazenamento.salvarCarta(carta);
      if (!mounted) return;
      setState(() => _idsJaSalvos.add(cartaCatalogo.id));
      _mostrarMensagem(status == StatusCarta.quero
          ? '${carta.nome} adicionada à lista "Quero" ❤️'
          : '${carta.nome} adicionada à sua coleção ✅');
    } on CatalogoException catch (e) {
      _mostrarMensagem(e.mensagem);
    } catch (e) {
      _mostrarMensagem('Não foi possível adicionar a carta.');
    } finally {
      if (mounted) setState(() => _idSendoAdicionado = null);
    }
  }

  /// Mostra a carta em tamanho grande, com os botões para adicionar.
  void _mostrarPreVisualizacao(CartaCatalogo carta) {
    final jaSalva = _idsJaSalvos.contains(carta.id);
    final queroPrimeiro = widget.statusPadrao == StatusCarta.quero;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (contextoSheet) {
        void escolher(StatusCarta status) {
          Navigator.pop(contextoSheet);
          _adicionar(carta, status);
        }

        final botaoQuero = FilledButton.icon(
          onPressed: () => escolher(StatusCarta.quero),
          icon: const Icon(Icons.favorite),
          label: const Text('Quero essa'),
        );
        final botaoTenho = FilledButton.tonalIcon(
          onPressed: () => escolher(StatusCarta.tenho),
          icon: const Icon(Icons.check_circle),
          label: const Text('Já tenho'),
        );

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 380,
                  child: TelaPokedex(
                    child: AspectRatio(
                      aspectRatio: 63 / 88,
                      child: _imagemDaCarta(carta, grande: true),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  carta.nome,
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                Text(
                  '${numeroPokedex(carta.numeroLocal)} · ${carta.id}',
                  style: const TextStyle(fontFamily: fonteMono),
                ),
                if (jaSalva)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Essa versão já está nas suas listas.',
                      style: TextStyle(fontStyle: FontStyle.italic),
                    ),
                  ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: queroPrimeiro ? botaoQuero : botaoTenho),
                    const SizedBox(width: 12),
                    Expanded(child: queroPrimeiro ? botaoTenho : botaoQuero),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _mostrarMensagem(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PokedexAppBar(
        titulo: 'Catálogo de cartas',
        compacta: true,
        carregando: _carregando || _idSendoAdicionado != null,
      ),
      body: PainelPokedex(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _buscaController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _buscar(),
                decoration: InputDecoration(
                  hintText: 'Nome da carta (ex.: Charizard, Pikachu ex)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    tooltip: 'Buscar',
                    onPressed: _carregando ? null : _buscar,
                    icon: const Icon(Icons.arrow_forward),
                  ),
                ),
              ),
            ),
            Expanded(child: _construirResultados()),
          ],
        ),
      ),
    );
  }

  Widget _construirResultados() {
    if (_carregando) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: CoresPokedex.vermelho),
            SizedBox(height: 12),
            Text(
              'Buscando cartas...',
              style: TextStyle(fontFamily: fonteMono),
            ),
          ],
        ),
      );
    }

    if (_erro != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              Text(_erro!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _buscar,
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar novamente'),
              ),
            ],
          ),
        ),
      );
    }

    if (!_jaBuscou) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Digite o nome de uma carta para ver todas as versões '
            'dela no catálogo.\n\nOs nomes estão em inglês, como '
            'impressos nas cartas internacionais.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (_resultados.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Nenhuma carta encontrada.\nConfira a grafia (em inglês).',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${_resultados.length} cartas encontradas · toque para adicionar',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              childAspectRatio: 0.56,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: _resultados.length,
            itemBuilder: (context, indice) =>
                _construirItem(_resultados[indice]),
          ),
        ),
      ],
    );
  }

  Widget _construirItem(CartaCatalogo carta) {
    final jaSalva = _idsJaSalvos.contains(carta.id);
    final adicionando = _idSendoAdicionado == carta.id;

    return InkWell(
      onTap: adicionando ? null : () => _mostrarPreVisualizacao(carta),
      borderRadius: BorderRadius.circular(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _imagemDaCarta(carta),
                  if (jaSalva)
                    const Positioned(
                      top: 4,
                      right: 4,
                      child: CircleAvatar(
                        radius: 12,
                        backgroundColor: Colors.green,
                        child: Icon(Icons.check, size: 16, color: Colors.white),
                      ),
                    ),
                  if (adicionando)
                    Container(
                      color: Colors.black45,
                      alignment: Alignment.center,
                      child: const CircularProgressIndicator(
                        color: Colors.white,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            carta.nome,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium,
          ),
          Text(
            numeroPokedex(carta.numeroLocal),
            style: const TextStyle(
              fontFamily: fonteMono,
              fontSize: 11,
              color: Colors.black45,
            ),
          ),
        ],
      ),
    );
  }

  /// Imagem do catálogo com carregamento e fallback quando não há imagem.
  Widget _imagemDaCarta(CartaCatalogo carta, {bool grande = false}) {
    final url = grande ? carta.imagemGrande : carta.imagemPequena;
    final semImagem = Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      child: const Text(
        'Sem imagem\nno catálogo',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 11),
      ),
    );
    if (url == null) return semImagem;

    return Image.network(
      url,
      fit: BoxFit.cover,
      loadingBuilder: (context, filho, progresso) => progresso == null
          ? filho
          : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      errorBuilder: (context, erro, stack) => semImagem,
    );
  }
}
