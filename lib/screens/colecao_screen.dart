import 'package:flutter/material.dart';

import '../models/carta.dart';
import '../services/armazenamento_service.dart';
import '../services/compartilhar_service.dart';
import '../theme/pokedex_tema.dart';
import '../utils/tipos_carta.dart';
import '../widgets/carta_tile.dart';
import '../widgets/pokedex_widgets.dart';
import 'busca_catalogo_screen.dart';
import 'cadastro_carta_screen.dart';
import 'detalhes_carta_screen.dart';
import 'scan_carta_screen.dart';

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

  // Filtros e ordenação da coleção.
  final Set<String> _tiposFiltrados = {};
  final Set<String> _raridadesFiltradas = {};
  _Ordem _ordem = _Ordem.nome;

  int get _quantidadeDeFiltros =>
      _tiposFiltrados.length + _raridadesFiltradas.length;

  @override
  void initState() {
    super.initState();
    _abas = TabController(length: 2, vsync: this);
    // Atualiza o texto do botão "+" quando o usuário troca de aba.
    _abas.addListener(() => setState(() {}));
    _carregarCartas();
    _carregarOrdem();
  }

  /// A ordenação escolhida fica salva no SharedPreferences.
  Future<void> _carregarOrdem() async {
    final salva = await _armazenamento.carregarOrdem();
    final ordem = _Ordem.values.where((o) => o.name == salva).firstOrNull;
    if (ordem != null && mounted) setState(() => _ordem = ordem);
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

  /// Cartas de uma aba, filtradas pela busca e pelos filtros, e ordenadas.
  List<Carta> _cartasDaAba(StatusCarta status) {
    final termo = _busca.trim().toLowerCase();
    final lista = _cartas.where((c) {
      if (c.status != status) return false;
      if (_tiposFiltrados.isNotEmpty && !_tiposFiltrados.contains(c.tipo)) {
        return false;
      }
      if (_raridadesFiltradas.isNotEmpty &&
          !_raridadesFiltradas.contains(c.raridade)) {
        return false;
      }
      if (termo.isEmpty) return true;
      return c.nome.toLowerCase().contains(termo) ||
          c.colecao.toLowerCase().contains(termo) ||
          c.numero.toLowerCase().contains(termo);
    }).toList();

    int porNome(Carta a, Carta b) =>
        a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
    int numeroDe(Carta c) =>
        int.tryParse(c.numero.split('/').first.replaceAll(RegExp(r'\D'), '')) ??
        9999;

    switch (_ordem) {
      case _Ordem.nome:
        lista.sort(porNome);
      case _Ordem.numero:
        lista.sort((a, b) {
          final porColecao = a.colecao.compareTo(b.colecao);
          return porColecao != 0
              ? porColecao
              : numeroDe(a).compareTo(numeroDe(b));
        });
      case _Ordem.recentes:
        lista.sort((a, b) => b.criadaEm.compareTo(a.criadaEm));
      case _Ordem.quantidade:
        lista.sort((a, b) {
          final porQuantidade = b.quantidade.compareTo(a.quantidade);
          return porQuantidade != 0 ? porQuantidade : porNome(a, b);
        });
      case _Ordem.raridade:
        // Das mais raras para as mais comuns (ordem da lista de raridades).
        lista.sort((a, b) {
          final porRaridade = raridades
              .indexOf(b.raridade)
              .compareTo(raridades.indexOf(a.raridade));
          return porRaridade != 0 ? porRaridade : porNome(a, b);
        });
    }
    return lista;
  }

  /// Painel com os filtros (tipo e raridade) e a ordenação.
  void _abrirFiltros() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (contextoSheet) => StatefulBuilder(
        // StatefulBuilder: atualiza o painel e a grade ao mesmo tempo.
        builder: (contextoSheet, atualizarPainel) {
          void mudar(VoidCallback mudanca) {
            setState(mudanca);
            atualizarPainel(() {});
          }

          Widget titulo(String texto) => Padding(
                padding: const EdgeInsets.fromLTRB(0, 12, 0, 6),
                child: Text(texto,
                    style: const TextStyle(
                        fontFamily: fonteMono, fontWeight: FontWeight.bold)),
              );

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('Filtros',
                            style: TextStyle(
                                fontSize: 20, fontWeight: FontWeight.w900)),
                        const Spacer(),
                        if (_quantidadeDeFiltros > 0)
                          TextButton.icon(
                            onPressed: () => mudar(() {
                              _tiposFiltrados.clear();
                              _raridadesFiltradas.clear();
                            }),
                            icon: const Icon(Icons.filter_alt_off),
                            label: const Text('Limpar'),
                          ),
                      ],
                    ),
                    titulo('ORDENAR POR'),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final ordem in _Ordem.values)
                          ChoiceChip(
                            avatar: Icon(ordem.icone, size: 16),
                            label: Text(ordem.rotulo),
                            selected: _ordem == ordem,
                            onSelected: (_) {
                              mudar(() => _ordem = ordem);
                              _armazenamento.salvarOrdem(ordem.name);
                            },
                          ),
                      ],
                    ),
                    titulo('TIPO'),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final tipo in tiposDeCarta)
                          FilterChip(
                            avatar: Icon(iconeDoTipo(tipo),
                                size: 16,
                                color: _tiposFiltrados.contains(tipo)
                                    ? Colors.white
                                    : corDoTipo(tipo)),
                            label: Text(tipo),
                            showCheckmark: false,
                            selected: _tiposFiltrados.contains(tipo),
                            selectedColor: corDoTipo(tipo),
                            labelStyle: TextStyle(
                              color: _tiposFiltrados.contains(tipo)
                                  ? Colors.white
                                  : null,
                            ),
                            onSelected: (marcado) => mudar(() => marcado
                                ? _tiposFiltrados.add(tipo)
                                : _tiposFiltrados.remove(tipo)),
                          ),
                      ],
                    ),
                    titulo('RARIDADE'),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final raridade in raridades)
                          FilterChip(
                            label: Text(raridade),
                            selected: _raridadesFiltradas.contains(raridade),
                            onSelected: (marcado) => mudar(() => marcado
                                ? _raridadesFiltradas.add(raridade)
                                : _raridadesFiltradas.remove(raridade)),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Pergunta como o usuário quer adicionar a carta.
  void _escolherComoAdicionar() {
    final ehAbaQuero = _statusDaAbaAtual == StatusCarta.quero;

    final opcaoBuscar = ListTile(
      leading: const Icon(Icons.travel_explore),
      title: const Text('Buscar no catálogo'),
      subtitle:
          const Text('Escolha entre milhares de cartas (precisa de internet)'),
      onTap: () {
        Navigator.pop(context);
        _abrirBusca();
      },
    );
    final opcaoFotografar = ListTile(
      leading: const Icon(Icons.document_scanner),
      title: const Text('Escanear minha carta'),
      subtitle: const Text(
        'Aponte a câmera e o app reconhece a carta sozinho',
      ),
      onTap: () {
        Navigator.pop(context);
        _abrirScan();
      },
    );
    final opcaoManual = ListTile(
      leading: const Icon(Icons.edit_note),
      title: const Text('Cadastrar à mão'),
      subtitle: const Text('Digite nome, número e coleção'),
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
              ? [opcaoBuscar, opcaoFotografar, opcaoManual]
              : [opcaoFotografar, opcaoBuscar, opcaoManual],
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

  Future<void> _abrirScan() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ScanCartaScreen(statusPadrao: _statusDaAbaAtual),
      ),
    );
    _carregarCartas(); // mostra as cartas adicionadas pelo scan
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
      appBar: PokedexAppBar(
        titulo: 'Card Scanner TCG',
        carregando: _carregando,
        acoes: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.share, color: Colors.white),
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
        inferior: TabBar(
          controller: _abas,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold),
          tabs: const [
            Tab(
              icon: Icon(Icons.catching_pokemon),
              text: 'Minha coleção',
              height: 56,
            ),
            Tab(
              icon: Icon(Icons.favorite_border),
              text: 'Quero',
              height: 56,
            ),
          ],
        ),
      ),
      body: PainelPokedex(child: _construirCorpo()),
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
            CircularProgressIndicator(color: CoresPokedex.vermelho),
            SizedBox(height: 12),
            Text(
              'Carregando sua coleção...',
              style: TextStyle(fontFamily: fonteMono),
            ),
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
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Buscar por nome, coleção ou número',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  onChanged: (texto) => setState(() => _busca = texto),
                ),
              ),
              const SizedBox(width: 8),
              // Botão de filtros, com a quantidade de filtros ativos.
              Badge(
                isLabelVisible: _quantidadeDeFiltros > 0,
                label: Text('$_quantidadeDeFiltros'),
                child: IconButton.filled(
                  tooltip: 'Filtros e ordenação',
                  style: IconButton.styleFrom(
                    backgroundColor: CoresPokedex.carcaca,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _abrirFiltros,
                  icon: const Icon(Icons.tune),
                ),
              ),
            ],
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
    final desejadas =
        _cartas.where((c) => c.status == StatusCarta.quero).length;
    final repetidas = tenho.where((c) => c.quantidade > 1).length;

    // Visor escuro com contadores, como a tela de dados da Pokédex.
    return Padding(
      padding: const EdgeInsets.all(12),
      child: VisorLcd(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        child: Row(
          children: [
            _itemResumo('CARTAS', totalCartas),
            _divisorResumo(),
            _itemResumo('REPETIDAS', repetidas),
            _divisorResumo(),
            _itemResumo('DESEJADAS', desejadas),
          ],
        ),
      ),
    );
  }

  Widget _itemResumo(String rotulo, int valor) {
    return Expanded(
      child: Column(
        children: [
          Text(
            valor.toString().padLeft(3, '0'),
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
            ),
          ),
          Text(
            rotulo,
            style: const TextStyle(fontSize: 10, letterSpacing: 1),
          ),
        ],
      ),
    );
  }

  Widget _divisorResumo() => Container(
        width: 1,
        height: 36,
        color: CoresPokedex.textoLcd.withValues(alpha: 0.3),
      );

  Widget _construirGrade(StatusCarta status) {
    final lista = _cartasDaAba(status);

    if (lista.isEmpty) {
      final String mensagem;
      if (_busca.isNotEmpty) {
        mensagem = 'Nenhuma carta encontrada para "$_busca".';
      } else if (_quantidadeDeFiltros > 0) {
        mensagem = 'Nenhuma carta com esses filtros.\n'
            'Toque no botão de filtros para mudar.';
      } else if (status == StatusCarta.tenho) {
        mensagem = 'Sua coleção está vazia.\nToque em "Nova carta" e '
            'escaneie sua primeira carta!';
      } else {
        mensagem = 'Nenhuma carta na lista de desejos.\nToque em '
            '"Nova desejada" e busque no catálogo as cartas que você '
            'quer conseguir.';
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.catching_pokemon,
                size: 72,
                color: Colors.black26,
              ),
              const SizedBox(height: 12),
              Text(mensagem, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.55,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: lista.length,
      itemBuilder: (context, indice) {
        final carta = lista[indice];
        return CartaTile(carta: carta, onTap: () => _abrirDetalhes(carta));
      },
    );
  }
}

/// Ordenações da coleção (o nome fica salvo no SharedPreferences).
enum _Ordem {
  nome('Nome A–Z', Icons.sort_by_alpha),
  numero('Coleção e número', Icons.format_list_numbered),
  recentes('Mais recentes', Icons.schedule),
  quantidade('Quantidade', Icons.layers),
  raridade('Mais raras', Icons.auto_awesome);

  final String rotulo;
  final IconData icone;
  const _Ordem(this.rotulo, this.icone);
}
