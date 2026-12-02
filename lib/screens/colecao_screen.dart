import 'package:flutter/material.dart';

import '../models/carta.dart';
import '../services/armazenamento_service.dart';
import '../services/compartilhar_service.dart';
import '../widgets/carta_tile.dart';
import 'busca_catalogo_screen.dart';
import 'cadastro_carta_screen.dart';
import 'detalhes_carta_screen.dart';

/// Tela inicial: mostra "Minha coleção" (cartas que o usuário tem)
/// e "Quero" (lista de desejos), com busca e um resumo da coleção.
class ColecaoScreen extends StatefulWidget {
  const ColecaoScreen({super.key});

  @override
  State<ColecaoScreen> createState() => _ColecaoScreenState();
}

class _ColecaoScreenState extends State<ColecaoScreen>
    with SingleTickerProviderStateMixin {
  final ArmazenamentoService _armazenamento = ArmazenamentoService();
  final CompartilharService _compartilhar = CompartilharService();
  late final TabController _abas;

  List<Carta> _cartas = [];
  bool _carregando = true;
  String? _erro;
  String _busca = '';

  @override
  void initState() {
    super.initState();
    _abas = TabController(length: 2, vsync: this);
    // Atualiza o texto do botão "+" quando o usuário troca de aba.
    _abas.addListener(() => setState(() {}));
    _carregarCartas();
  }

  @override
  void dispose() {
    _abas.dispose();
    super.dispose();
  }

  /// Lê a coleção salva no SharedPreferences.
  Future<void> _carregarCartas() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final cartas = await _armazenamento.carregarCartas();
      if (!mounted) return;
      setState(() {
        _cartas = cartas;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = 'Não foi possível carregar sua coleção.';
        _carregando = false;
      });
    }
  }

  StatusCarta get _statusDaAbaAtual =>
      _abas.index == 0 ? StatusCarta.tenho : StatusCarta.quero;

  /// Cartas de uma aba, filtradas pela busca e em ordem alfabética.
  List<Carta> _cartasDaAba(StatusCarta status) {
    final termo = _busca.trim().toLowerCase();
    final lista = _cartas.where((c) {
      if (c.status != status) return false;
      if (termo.isEmpty) return true;
      return c.nome.toLowerCase().contains(termo) ||
          c.colecao.toLowerCase().contains(termo) ||
          c.numero.toLowerCase().contains(termo);
    }).toList();
    lista.sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
    return lista;
  }

  /// Pergunta como o usuário quer adicionar a carta.
  void _escolherComoAdicionar() {
    final ehAbaQuero = _statusDaAbaAtual == StatusCarta.quero;

    final opcaoBuscar = ListTile(
      leading: const Icon(Icons.travel_explore),
      title: const Text('Buscar no catálogo'),
      subtitle: const Text('Escolha entre milhares de cartas (precisa de internet)'),
      onTap: () {
        Navigator.pop(context);
        _abrirBusca();
      },
    );
    final opcaoFotografar = ListTile(
      leading: const Icon(Icons.photo_camera),
      title: const Text('Fotografar minha carta'),
      subtitle: const Text('Tire uma foto e preencha os dados'),
      onTap: () {
        Navigator.pop(context);
        _abrirCadastro();
      },
    );

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (contextoSheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          // Na aba "Quero" a busca aparece primeiro; na coleção, a câmera.
          children: ehAbaQuero
              ? [opcaoBuscar, opcaoFotografar]
              : [opcaoFotografar, opcaoBuscar],
        ),
      ),
    );
  }

  Future<void> _abrirBusca() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            BuscaCatalogoScreen(statusPadrao: _statusDaAbaAtual),
      ),
    );
    _carregarCartas(); // mostra as cartas adicionadas pela busca
  }

  Future<void> _abrirCadastro() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            CadastroCartaScreen(statusInicial: _statusDaAbaAtual),
      ),
    );
    _carregarCartas(); // recarrega para mostrar a carta nova
  }

  Future<void> _abrirDetalhes(Carta carta) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DetalhesCartaScreen(carta: carta),
      ),
    );
    _carregarCartas(); // a carta pode ter sido editada ou excluída
  }

  /// Compartilha a lista de desejos ou as repetidas, conforme o menu.
  Future<void> _compartilharLista(String qualLista) async {
    final List<Carta> lista;
    if (qualLista == 'desejos') {
      lista = _cartas.where((c) => c.status == StatusCarta.quero).toList();
    } else {
      lista = _cartas
          .where((c) => c.status == StatusCarta.tenho && c.quantidade > 1)
          .toList();
    }

    if (lista.isEmpty) {
      _mostrarMensagem(qualLista == 'desejos'
          ? 'Sua lista de desejos está vazia.'
          : 'Você ainda não tem cartas repetidas.');
      return;
    }

    try {
      if (qualLista == 'desejos') {
        await _compartilhar.compartilharListaDeDesejos(lista);
      } else {
        await _compartilhar.compartilharRepetidas(lista);
      }
    } catch (e) {
      _mostrarMensagem('Não foi possível abrir o compartilhamento.');
    }
  }

  void _mostrarMensagem(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Card Scanner TCG'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.share),
            tooltip: 'Compartilhar listas',
            onSelected: _compartilharLista,
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'desejos',
                child: ListTile(
                  leading: Icon(Icons.favorite),
                  title: Text('Compartilhar lista de desejos'),
                ),
              ),
              PopupMenuItem(
                value: 'repetidas',
                child: ListTile(
                  leading: Icon(Icons.swap_horiz),
                  title: Text('Compartilhar repetidas p/ troca'),
                ),
              ),
            ],
          ),
        ],
        bottom: TabBar(
          controller: _abas,
          tabs: const [
            Tab(icon: Icon(Icons.collections_bookmark), text: 'Minha coleção'),
            Tab(icon: Icon(Icons.favorite_border), text: 'Quero'),
          ],
        ),
      ),
      body: _construirCorpo(),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _carregando ? null : _escolherComoAdicionar,
        icon: const Icon(Icons.add),
        label: Text(_abas.index == 0 ? 'Nova carta' : 'Nova desejada'),
      ),
    );
  }

  Widget _construirCorpo() {
    // Mensagem de carregamento enquanto lê os dados salvos.
    if (_carregando) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Carregando sua coleção...'),
          ],
        ),
      );
    }

    // Mensagem de erro com opção de tentar de novo.
    if (_erro != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              Text(_erro!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _carregarCartas,
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar novamente'),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        _construirResumo(),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Buscar por nome, coleção ou número',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (texto) => setState(() => _busca = texto),
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _abas,
            children: [
              _construirGrade(StatusCarta.tenho),
              _construirGrade(StatusCarta.quero),
            ],
          ),
        ),
      ],
    );
  }

  /// Pequeno painel com números da coleção.
  Widget _construirResumo() {
    final tenho = _cartas.where((c) => c.status == StatusCarta.tenho);
    final totalCartas = tenho.fold<int>(0, (soma, c) => soma + c.quantidade);
    final desejadas = _cartas.where((c) => c.status == StatusCarta.quero).length;
    final repetidas = tenho.where((c) => c.quantidade > 1).length;

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          _itemResumo('Cartas', totalCartas, Icons.style),
          _itemResumo('Repetidas', repetidas, Icons.swap_horiz),
          _itemResumo('Desejadas', desejadas, Icons.favorite),
        ],
      ),
    );
  }

  Widget _itemResumo(String rotulo, int valor, IconData icone) {
    final tema = Theme.of(context);
    return Expanded(
      child: Card(
        color: tema.colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            children: [
              Icon(icone, color: tema.colorScheme.onPrimaryContainer),
              Text(
                '$valor',
                style: tema.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: tema.colorScheme.onPrimaryContainer,
                ),
              ),
              Text(rotulo, style: tema.textTheme.labelSmall),
            ],
          ),
        ),
      ),
    );
  }

  Widget _construirGrade(StatusCarta status) {
    final lista = _cartasDaAba(status);

    if (lista.isEmpty) {
      final String mensagem;
      if (_busca.isNotEmpty) {
        mensagem = 'Nenhuma carta encontrada para "$_busca".';
      } else if (status == StatusCarta.tenho) {
        mensagem = 'Sua coleção está vazia.\nToque em "Nova carta" e '
            'fotografe sua primeira carta!';
      } else {
        mensagem = 'Nenhuma carta na lista de desejos.\nToque em '
            '"Nova desejada" e busque no catálogo as cartas que você '
            'quer conseguir.';
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(mensagem, textAlign: TextAlign.center),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.58,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: lista.length,
      itemBuilder: (context, indice) {
        final carta = lista[indice];
        return CartaTile(carta: carta, onTap: () => _abrirDetalhes(carta));
      },
    );
  }
}
